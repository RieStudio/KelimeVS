import { describe, expect, it } from 'vitest';
import { normalizeGooglePhotoUrl } from '../src/photoUrl';

describe('normalizeGooglePhotoUrl', () => {
  it('geçerli lh3.googleusercontent.com ve *.googleusercontent.com URLlerini =s128-c ile normalize eder', () => {
    expect(
      normalizeGooglePhotoUrl('https://lh3.googleusercontent.com/a/ACg8ocK123=s96-c')
    ).toBe('https://lh3.googleusercontent.com/a/ACg8ocK123=s128-c');

    expect(
      normalizeGooglePhotoUrl('https://lh3.googleusercontent.com/a/ACg8ocK123=s400')
    ).toBe('https://lh3.googleusercontent.com/a/ACg8ocK123=s128-c');

    expect(
      normalizeGooglePhotoUrl('https://lh4.googleusercontent.com/a/ACg8ocK123')
    ).toBe('https://lh4.googleusercontent.com/a/ACg8ocK123=s128-c');

    expect(
      normalizeGooglePhotoUrl('  https://lh3.googleusercontent.com/a-/ALV-UjX=w200-h200-c  ')
    ).toBe('https://lh3.googleusercontent.com/a-/ALV-UjX=s128-c');
  });

  it('geçersiz protokol, alan adı, userinfo, port ve aşırı uzun URLleri reddeder', () => {
    expect(normalizeGooglePhotoUrl(undefined)).toBeNull();
    expect(normalizeGooglePhotoUrl('')).toBeNull();
    expect(normalizeGooglePhotoUrl('http://lh3.googleusercontent.com/a/123')).toBeNull();
    expect(normalizeGooglePhotoUrl('javascript:alert(1)')).toBeNull();
    expect(normalizeGooglePhotoUrl('https://evil.com/a/123')).toBeNull();
    expect(normalizeGooglePhotoUrl('https://googleusercontent.com.evil.com/a/123')).toBeNull();
    expect(normalizeGooglePhotoUrl('https://user:pass@lh3.googleusercontent.com/a/123')).toBeNull();
    expect(normalizeGooglePhotoUrl('https://lh3.googleusercontent.com:8443/a/123')).toBeNull();
    expect(normalizeGooglePhotoUrl('https://lh3.googleusercontent.com/')).toBeNull();

    const longUrl = `https://lh3.googleusercontent.com/a/${'x'.repeat(500)}`;
    expect(longUrl.length).toBeGreaterThan(512);
    expect(normalizeGooglePhotoUrl(longUrl)).toBeNull();
  });
});
