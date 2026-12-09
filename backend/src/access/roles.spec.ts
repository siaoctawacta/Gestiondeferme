import { mustHaveTwoFactor } from './roles';

describe('mustHaveTwoFactor', () => {
  it.each([
    'SUPER_ADMIN',
    'PROPRIETAIRE',
    'DIRECTEUR_FERME',
    'COMPTABLE',
  ] as const)('is true for %s', (role) => {
    expect(mustHaveTwoFactor({ role })).toBe(true);
    expect(mustHaveTwoFactor({ role, twoFactorExempt: false })).toBe(true);
  });

  it('is false for a role without a mandatory second factor', () => {
    expect(mustHaveTwoFactor({ role: 'AUDITEUR' })).toBe(false);
  });

  it('is false for an exempt (demo) account whatever its role', () => {
    expect(
      mustHaveTwoFactor({ role: 'SUPER_ADMIN', twoFactorExempt: true }),
    ).toBe(false);
  });
});
