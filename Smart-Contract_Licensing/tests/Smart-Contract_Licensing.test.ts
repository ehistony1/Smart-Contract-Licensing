import { describe, it, expect, beforeEach } from 'vitest';

// Mock contract state and functions for testing
class IPLicensingContract {
  constructor() {
    this.reset();
  }

  reset() {
    this.totalIPs = 0;
    this.totalLicenses = 0;
    this.currentTimestamp = 0;
    this.ipAssets = new Map();
    this.licenses = new Map();
    this.ipRevenues = new Map();
    this.userIPs = new Map();
    this.userLicenses = new Map();
    
    // Initialize license types
    this.licenseTypes = new Map([
      ['BASIC', { multiplier: 1, maxDurationDays: 365, isActive: true }],
      ['PREMIUM', { multiplier: 3, maxDurationDays: 730, isActive: true }],
      ['EXCLUSIVE', { multiplier: 10, maxDurationDays: 1825, isActive: true }],
      ['PERPETUAL', { multiplier: 50, maxDurationDays: 36500, isActive: true }]
    ]);
  }

  incrementTimestamp() {
    this.currentTimestamp += 1;
    return this.currentTimestamp;
  }

  registerIP(owner, title, description, category, pricePerLicense, royaltyPercentage) {
    if (pricePerLicense <= 0) return { error: 'ERR_INVALID_AMOUNT' };
    if (royaltyPercentage > 100) return { error: 'ERR_INVALID_AMOUNT' };

    const newIPId = this.totalIPs + 1;
    const currentTime = this.incrementTimestamp();

    this.ipAssets.set(newIPId, {
      owner,
      title,
      description,
      category,
      pricePerLicense,
      royaltyPercentage,
      isActive: true,
      createdTimestamp: currentTime
    });

    this.ipRevenues.set(newIPId, {
      totalEarned: 0,
      totalLicenses: 0,
      lastPaymentTimestamp: 0
    });

    this.userIPs.set(`${owner}-${newIPId}`, { isOwner: true });
    this.totalIPs = newIPId;

    return { ok: newIPId };
  }

  purchaseLicense(licensee, ipId, licenseType, durationDays, terms) {
    const ipData = this.ipAssets.get(ipId);
    if (!ipData) return { error: 'ERR_NOT_FOUND' };
    if (!ipData.isActive) return { error: 'ERR_NOT_FOUND' };

    const typeData = this.licenseTypes.get(licenseType);
    if (!typeData) return { error: 'ERR_INVALID_LICENSE_TYPE' };
    if (!typeData.isActive) return { error: 'ERR_INVALID_LICENSE_TYPE' };

    if (durationDays > typeData.maxDurationDays) return { error: 'ERR_INVALID_AMOUNT' };
    if (licensee === ipData.owner) return { error: 'ERR_UNAUTHORIZED' };
    if (durationDays <= 0) return { error: 'ERR_INVALID_AMOUNT' };

    const newLicenseId = this.totalLicenses + 1;
    const totalCost = ipData.pricePerLicense * typeData.multiplier;
    const startTime = this.incrementTimestamp();
    const endTime = startTime + (durationDays * 86400);

    this.licenses.set(newLicenseId, {
      ipId,
      licensee,
      licenseType,
      durationDays,
      amountPaid: totalCost,
      startTimestamp: startTime,
      endTimestamp: endTime,
      isActive: true,
      terms
    });

    // Update revenue tracking
    const currentRevenue = this.ipRevenues.get(ipId);
    this.ipRevenues.set(ipId, {
      totalEarned: currentRevenue.totalEarned + totalCost,
      totalLicenses: currentRevenue.totalLicenses + 1,
      lastPaymentTimestamp: startTime
    });

    this.userLicenses.set(`${licensee}-${newLicenseId}`, { hasLicense: true });
    this.totalLicenses = newLicenseId;

    return { ok: newLicenseId };
  }

  getIPAsset(ipId) {
    return this.ipAssets.get(ipId) || null;
  }

  getLicense(licenseId) {
    return this.licenses.get(licenseId) || null;
  }

  getIPRevenue(ipId) {
    return this.ipRevenues.get(ipId) || null;
  }

  calculateLicenseCost(ipId, licenseType) {
    const ipData = this.ipAssets.get(ipId);
    if (!ipData) return { error: 'ERR_NOT_FOUND' };

    const typeData = this.licenseTypes.get(licenseType);
    if (!typeData) return { error: 'ERR_INVALID_LICENSE_TYPE' };

    return { ok: ipData.pricePerLicense * typeData.multiplier };
  }

  getTotalIPs() {
    return this.totalIPs;
  }

  getTotalLicenses() {
    return this.totalLicenses;
  }
}

describe('IP Licensing Contract', () => {
  let contract;
  const owner1 = 'SP1HTBVD3JG9C05J7HBJTHGR0GGW7KX17ECXP2D4Y';
  const licensee1 = 'SP2HTBVD3JG9C05J7HBJTHGR0GGW7KX17ECXP2D4Y';

  beforeEach(() => {
    contract = new IPLicensingContract();
  });

  describe('IP Registration', () => {
    it('should register new IP successfully', () => {
      const result = contract.registerIP(
        owner1,
        'Test Patent',
        'A revolutionary test patent',
        'Technology',
        1000,
        10
      );

      expect(result.ok).toBe(1);
      expect(contract.getTotalIPs()).toBe(1);

      const ipData = contract.getIPAsset(1);
      expect(ipData.owner).toBe(owner1);
      expect(ipData.title).toBe('Test Patent');
      expect(ipData.pricePerLicense).toBe(1000);
      expect(ipData.isActive).toBe(true);
    });

    it('should reject IP with invalid price', () => {
      const result = contract.registerIP(
        owner1,
        'Test Patent',
        'Description',
        'Technology',
        0, // Invalid price
        10
      );

      expect(result.error).toBe('ERR_INVALID_AMOUNT');
      expect(contract.getTotalIPs()).toBe(0);
    });

    it('should reject IP with invalid royalty percentage', () => {
      const result = contract.registerIP(
        owner1,
        'Test Patent',
        'Description',
        'Technology',
        1000,
        150 // Invalid royalty > 100%
      );

      expect(result.error).toBe('ERR_INVALID_AMOUNT');
      expect(contract.getTotalIPs()).toBe(0);
    });
  });

  describe('License Purchasing', () => {
    beforeEach(() => {
      // Register an IP first
      contract.registerIP(
        owner1,
        'Test Patent',
        'A revolutionary test patent',
        'Technology',
        1000,
        10
      );
    });

    it('should purchase basic license successfully', () => {
      const result = contract.purchaseLicense(
        licensee1,
        1,
        'BASIC',
        30,
        'Standard usage terms'
      );

      expect(result.ok).toBe(1);
      expect(contract.getTotalLicenses()).toBe(1);

      const license = contract.getLicense(1);
      expect(license.licensee).toBe(licensee1);
      expect(license.licenseType).toBe('BASIC');
      expect(license.durationDays).toBe(30);
      expect(license.amountPaid).toBe(1000); // base price * 1 (BASIC multiplier)
    });

    it('should calculate premium license cost correctly', () => {
      const result = contract.purchaseLicense(
        licensee1,
        1,
        'PREMIUM',
        60,
        'Premium usage terms'
      );

      expect(result.ok).toBe(1);

      const license = contract.getLicense(1);
      expect(license.amountPaid).toBe(3000); // base price * 3 (PREMIUM multiplier)
    });

    it('should update revenue tracking after purchase', () => {
      contract.purchaseLicense(licensee1, 1, 'BASIC', 30, 'Terms');

      const revenue = contract.getIPRevenue(1);
      expect(revenue.totalEarned).toBe(1000);
      expect(revenue.totalLicenses).toBe(1);
      expect(revenue.lastPaymentTimestamp).toBeGreaterThan(0);
    });

    it('should reject license purchase by IP owner', () => {
      const result = contract.purchaseLicense(
        owner1, // Same as IP owner
        1,
        'BASIC',
        30,
        'Terms'
      );

      expect(result.error).toBe('ERR_UNAUTHORIZED');
    });

    it('should reject license for non-existent IP', () => {
      const result = contract.purchaseLicense(
        licensee1,
        999, // Non-existent IP
        'BASIC',
        30,
        'Terms'
      );

      expect(result.error).toBe('ERR_NOT_FOUND');
    });

    it('should reject invalid license type', () => {
      const result = contract.purchaseLicense(
        licensee1,
        1,
        'INVALID_TYPE',
        30,
        'Terms'
      );

      expect(result.error).toBe('ERR_INVALID_LICENSE_TYPE');
    });
  });

  describe('License Cost Calculation', () => {
    beforeEach(() => {
      contract.registerIP(owner1, 'Test Patent', 'Description', 'Tech', 1000, 10);
    });

    it('should calculate costs for different license types', () => {
      const basicCost = contract.calculateLicenseCost(1, 'BASIC');
      const premiumCost = contract.calculateLicenseCost(1, 'PREMIUM');
      const exclusiveCost = contract.calculateLicenseCost(1, 'EXCLUSIVE');
      const perpetualCost = contract.calculateLicenseCost(1, 'PERPETUAL');

      expect(basicCost.ok).toBe(1000);   // 1000 * 1
      expect(premiumCost.ok).toBe(3000); // 1000 * 3
      expect(exclusiveCost.ok).toBe(10000); // 1000 * 10
      expect(perpetualCost.ok).toBe(50000); // 1000 * 50
    });
  });

  describe('Contract State', () => {
    it('should track total IPs and licenses correctly', () => {
      expect(contract.getTotalIPs()).toBe(0);
      expect(contract.getTotalLicenses()).toBe(0);

      // Register 2 IPs
      contract.registerIP(owner1, 'Patent 1', 'Desc 1', 'Tech', 1000, 10);
      contract.registerIP(owner1, 'Patent 2', 'Desc 2', 'Tech', 2000, 15);

      expect(contract.getTotalIPs()).toBe(2);

      // Purchase 3 licenses
      contract.purchaseLicense(licensee1, 1, 'BASIC', 30, 'Terms 1');
      contract.purchaseLicense(licensee1, 2, 'PREMIUM', 60, 'Terms 2');
      contract.purchaseLicense(licensee1, 1, 'EXCLUSIVE', 90, 'Terms 3');

      expect(contract.getTotalLicenses()).toBe(3);
    });

    it('should maintain separate revenue tracking per IP', () => {
      // Register 2 IPs with different prices
      contract.registerIP(owner1, 'Patent 1', 'Desc 1', 'Tech', 1000, 10);
      contract.registerIP(owner1, 'Patent 2', 'Desc 2', 'Tech', 2000, 15);

      // Purchase licenses for both
      contract.purchaseLicense(licensee1, 1, 'BASIC', 30, 'Terms'); // 1000
      contract.purchaseLicense(licensee1, 2, 'PREMIUM', 60, 'Terms'); // 6000

      const revenue1 = contract.getIPRevenue(1);
      const revenue2 = contract.getIPRevenue(2);

      expect(revenue1.totalEarned).toBe(1000);
      expect(revenue1.totalLicenses).toBe(1);

      expect(revenue2.totalEarned).toBe(6000);
      expect(revenue2.totalLicenses).toBe(1);
    });
  });
});