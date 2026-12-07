import { describe, expect, it, vi } from 'vitest';
import { DatabaseSync } from 'node:sqlite';

vi.mock('cloudflare:workers', () => ({
  DurableObject: class {
    ctx: unknown;
    env: unknown;
    constructor(ctx: unknown, env: unknown) {
      this.ctx = ctx;
      this.env = env;
    }
  },
}));

import { UserProfile } from '../src/userProfile';
import worker, { type Env } from '../src/index';

function createMockCtx() {
  const db = new DatabaseSync(':memory:');
  const sql = {
    exec<T extends Record<string, any>>(query: string, ...bindings: any[]) {
      const trimmed = query.trim();
      const upper = trimmed.toUpperCase();
      if (
        upper.startsWith('BEGIN') ||
        upper.startsWith('COMMIT') ||
        upper.startsWith('ROLLBACK') ||
        upper.startsWith('SAVEPOINT')
      ) {
        throw new Error(
          'The Durable Object storage SQLite database does not allow manual transactions. Use state.storage.transaction() or state.storage.transactionSync() instead.'
        );
      }
      if (
        trimmed.toUpperCase().startsWith('SELECT') ||
        trimmed.toUpperCase().startsWith('PRAGMA')
      ) {
        const stmt = db.prepare(trimmed);
        const rows = stmt.all(...bindings) as T[];
        return {
          toArray: () => rows,
          one: () => rows[0],
          [Symbol.iterator]: () => rows[Symbol.iterator](),
        };
      } else {
        if (bindings.length > 0) {
          const stmt = db.prepare(trimmed);
          stmt.run(...bindings);
        } else {
          db.exec(trimmed);
        }
        return {
          toArray: () => [],
          one: () => undefined as any,
          [Symbol.iterator]: () => [][Symbol.iterator](),
        };
      }
    },
  };

  return {
    storage: {
      sql,
      transactionSync<T>(closure: () => T): T {
        db.exec('BEGIN TRANSACTION');
        try {
          const res = closure();
          db.exec('COMMIT');
          return res;
        } catch (err) {
          try {
            db.exec('ROLLBACK');
          } catch {}
          throw err;
        }
      },
    },
  } as unknown as DurableObjectState;
}

function createEnv(overrides?: Partial<Env>): Env {
  return {
    MATCHMAKER: {} as any,
    MATCH_ROOM: {} as any,
    USER_PROFILE: {} as any,
    START_COINS: '100',
    WIN_COINS: '24',
    LOSS_COINS: '12',
    DISCONNECT_WIN_COINS: '24',
    DISCONNECT_LOSS_COINS: '0',
    DAILY_MATCH_COIN_CAP: '300',
    ...overrides,
  };
}

describe('UserProfile Durable Object - SQLite & Ekonomi Kuralları', () => {
  it('1. Yeni kullanıcı profili başlangıç bakiyesiyle oluşturulur', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const profileDO = new UserProfile(ctx, env);

    const profile = await profileDO.getProfile('user_alice');
    expect(profile.uid).toBe('user_alice');
    expect(profile.nickname).toBeNull();
    expect(profile.coins).toBe(100);
    expect(profile.stats).toEqual({ played: 0, won: 0, lost: 0, correctAnswers: 0 });
    expect(profile.createdAt).toBeGreaterThan(0);
  });

  it('2. START_COINS ortam değişkeni farklı verilirse o değer esas alınır', async () => {
    const ctx = createMockCtx();
    const env = createEnv({ START_COINS: '250' });
    const profileDO = new UserProfile(ctx, env);

    const profile = await profileDO.getProfile('user_bob');
    expect(profile.coins).toBe(250);
  });

  it('3. Takma ad doğrulama kurallarına göre güncellenir veya reddedilir', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const profileDO = new UserProfile(ctx, env);

    // Geçerli ad
    const res = await profileDO.setNickname('  Ahmet_10  ', 'user_1');
    expect(res.ok).toBe(true);
    expect(res.nickname).toBe('Ahmet_10');

    const updated = await profileDO.getProfile('user_1');
    expect(updated.nickname).toBe('Ahmet_10');

    // Geçersiz ad (2 karakter, çok kısa)
    await expect(profileDO.setNickname('ab', 'user_1')).rejects.toThrow('invalid_nickname');

    // Geçersiz ad (yasak karakter)
    await expect(profileDO.setNickname('User@123', 'user_1')).rejects.toThrow('invalid_nickname');

    // Yasaklı / rezerve ad
    await expect(profileDO.setNickname('Admin_Ahmet', 'user_1')).rejects.toThrow('reserved_nickname');
  });

  it('3b. Takma ad 24 saat içinde 2 kez değiştirme (kayan pencere) kuralı doğru uygulanır', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const profileDO = new UserProfile(ctx, env);

    const t0 = 1_000_000_000;

    // 1. İlk belirleme serbesttir ve kota harcamaz
    const r1 = await profileDO.setNickname('IlkAdim', 'user_cd', t0);
    expect(r1.ok).toBe(true);
    expect(r1.nickname).toBe('IlkAdim');

    // 2. İlk adın 10 dk sonrası 1. değişiklik: başarılı
    const t1 = t0 + 10 * 60 * 1000;
    const r2 = await profileDO.setNickname('IkinciAdim', 'user_cd', t1);
    expect(r2.ok).toBe(true);
    expect(r2.nickname).toBe('IkinciAdim');

    // 3. Ondan 20 dk sonra 2. değişiklik: başarılı
    const t2 = t1 + 20 * 60 * 1000;
    const r3 = await profileDO.setNickname('UcuncuAdim', 'user_cd', t2);
    expect(r3.ok).toBe(true);
    expect(r3.nickname).toBe('UcuncuAdim');

    // 4. Ondan 5 dk sonra 3. deneme: 429 nickname_cooldown fırlatılır
    const t3 = t2 + 5 * 60 * 1000;
    try {
      await profileDO.setNickname('DorduncuAdim', 'user_cd', t3);
      expect.unreachable('nickname_cooldown hatası fırlatılmalıydı');
    } catch (err) {
      expect((err as Error).message).toBe('nickname_cooldown');
      const expectedRemaining = Math.ceil((t1 + 24 * 3600 * 1000 - t3) / 1000);
      expect((err as any).remainingSeconds).toBe(expectedRemaining);
    }

    // 5. 1. değişikliğin 24 saat + 1 sn sonrası: bir hak açılır, değişiklik başarılı olur
    const t4 = t1 + 86401 * 1000;
    const r4 = await profileDO.setNickname('DorduncuAdim', 'user_cd', t4);
    expect(r4.ok).toBe(true);
    expect(r4.nickname).toBe('DorduncuAdim');

    // 6. Hemen ardından tekrar deneme 429 alır (çünkü 2. değişiklik henüz dolmadı)
    try {
      await profileDO.setNickname('BesinciAdim', 'user_cd', t4 + 1000);
      expect.unreachable('nickname_cooldown hatası fırlatılmalıydı');
    } catch (err) {
      expect((err as Error).message).toBe('nickname_cooldown');
    }
  });

  it('4. applyMatchReward galibiyet, mağlubiyet ve kopma ödüllerini doğru uygular', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const profileDO = new UserProfile(ctx, env);

    // Başlangıç: 100 jeton
    // 1. Normal Galibiyet (+24 taban + 20 ilk galibiyet = 44)
    const r1 = await profileDO.applyMatchReward({
      matchId: 'match_1',
      outcome: 'win',
      uid: 'user_1',
    });
    expect(r1.coinsAwarded).toBe(44);
    expect(r1.coins).toBe(144);

    // 2. Normal Mağlubiyet (+12)
    const r2 = await profileDO.applyMatchReward({
      matchId: 'match_2',
      outcome: 'loss',
      uid: 'user_1',
    });
    expect(r2.coinsAwarded).toBe(12);
    expect(r2.coins).toBe(156);

    // 3. Rakip bağlantısı koptuğu için galibiyet (+24)
    const r3 = await profileDO.applyMatchReward({
      matchId: 'match_3',
      outcome: 'win_by_opponent_disconnect',
      uid: 'user_1',
    });
    expect(r3.coinsAwarded).toBe(24);
    expect(r3.coins).toBe(180);

    // 4. Kendi bağlantısı koptuğu için mağlubiyet (+0)
    const r4 = await profileDO.applyMatchReward({
      matchId: 'match_4',
      outcome: 'loss_by_disconnect',
      uid: 'user_1',
    });
    expect(r4.coinsAwarded).toBe(0);
    expect(r4.coins).toBe(180);

    const stats = (await profileDO.getProfile('user_1')).stats;
    expect(stats.played).toBe(4);
    expect(stats.won).toBe(2);
    expect(stats.lost).toBe(2);
  });

  it('5. İdempotentlik: Aynı matchId için ödül ve istatistik asla ikinci kez yazılmaz', async () => {
    const ctx = createMockCtx();
    const env = createEnv();
    const profileDO = new UserProfile(ctx, env);

    // İlk çağrı (1. galibiyet: 24 + 20 = 44)
    const firstCall = await profileDO.applyMatchReward({
      matchId: 'match_idempotent_test',
      outcome: 'win',
      uid: 'user_1',
    });
    expect(firstCall.coinsAwarded).toBe(44);
    expect(firstCall.coins).toBe(144);

    // İkinci çağrı (aynı matchId)
    const secondCall = await profileDO.applyMatchReward({
      matchId: 'match_idempotent_test',
      outcome: 'win',
      uid: 'user_1',
    });
    expect(secondCall.alreadyProcessed).toBe(true);
    expect(secondCall.coinsAwarded).toBe(44);
    expect(secondCall.coins).toBe(144);

    const profile = await profileDO.getProfile('user_1');
    expect(profile.coins).toBe(144);
    expect(profile.stats.played).toBe(1);
    expect(profile.stats.won).toBe(1);
  });

  it('6. Günlük kazanç üst sınırı (DAILY_MATCH_COIN_CAP = 300) aşılamaz', async () => {
    const ctx = createMockCtx();
    const env = createEnv({ DAILY_MATCH_COIN_CAP: '300' });
    const profileDO = new UserProfile(ctx, env);

    // 10 galibiyet: 9*24 + 20 (ilk galibiyet) + 10 (3 seri) + 15 (5 seri) + 24 = 285 jeton
    for (let i = 1; i <= 10; i++) {
      await profileDO.applyMatchReward({
        matchId: `m_${i}`,
        outcome: 'win',
        uid: 'user_cap',
      });
    }

    // 11. maç: 24 yerine kalan 15 jetonla 300 tavanına tamamlar
    const r11Cap = await profileDO.applyMatchReward({
      matchId: 'm_11',
      outcome: 'win',
      uid: 'user_cap',
    });
    expect(r11Cap.coinsAwarded).toBe(15);
    expect(r11Cap.coins).toBe(100 + 300); // 400

    // 12. maç: Günlük sınır dolduğu için coinsAwarded = 0 olmalıdır
    const r12Cap = await profileDO.applyMatchReward({
      matchId: 'm_12',
      outcome: 'win',
      uid: 'user_cap',
    });
    expect(r12Cap.coinsAwarded).toBe(0);
    expect(r12Cap.coins).toBe(400);

    // İstatistik ise artmaya devam eder
    const profile = await profileDO.getProfile('user_cap');
    expect(profile.stats.played).toBe(12);
    expect(profile.stats.won).toBe(12);
  });

  describe('Misafir (Anonim) Otomatik Takma Ad & Migrasyon & Cooldown', () => {
    it('7. Misafir kullanıcı profili ilk oluşturulduğunda M-#### formatında ad üretilir (1000-9999 aralığında)', async () => {
      const ctx = createMockCtx();
      const env = createEnv();
      const profileDO = new UserProfile(ctx, env);

      const profile = await profileDO.getProfile('guest_user_1', 0, true);
      expect(profile.isGuest).toBe(true);
      expect(profile.isSystemNickname).toBe(true);
      expect(profile.nickname).toMatch(/^M-[1-9]\d{3}$/);
    });

    it('8. Mevcut misafir kullanıcı özel ad seçmiş olsa bile getProfile ile M-#### adına tembel dönüştürülür ve idempotenttir', async () => {
      const ctx = createMockCtx();
      const env = createEnv();
      const profileDO = new UserProfile(ctx, env);
      (profileDO as any).ensureSchema();

      // 1. Önce eski sistemde ad seçmiş bir profil oluştur (is_guest = 1, nickname = 'EskiOzelAd')
      ctx.storage.sql.exec(
        `INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, is_guest, is_system_nickname, nickname_updated_at)
         VALUES ('guest_legacy', 'EskiOzelAd', 100, 0, 0, 0, 0, 1000, 'classic', 1, 0, 500)`
      );

      // 2. getProfile çağrıldığında M-#### formatına dönüştürülür
      const migrated = await profileDO.getProfile('guest_legacy', 0, true);
      expect(migrated.isGuest).toBe(true);
      expect(migrated.isSystemNickname).toBe(true);
      expect(migrated.nickname).toMatch(/^M-[1-9]\d{3}$/);
      expect(migrated.nickname).not.toBe('EskiOzelAd');

      // 3. İdempotentlik: ikinci getProfile çağrısı aynı adı korur
      const secondCall = await profileDO.getProfile('guest_legacy', 0, true);
      expect(secondCall.nickname).toBe(migrated.nickname);
    });

    it('9. Misafir kullanıcı setNickname çağırmaya çalışırsa guest_nickname_locked hatası fırlatılır', async () => {
      const ctx = createMockCtx();
      const env = createEnv();
      const profileDO = new UserProfile(ctx, env);

      await profileDO.getProfile('guest_user_locked', 0, true);

      await expect(
        profileDO.setNickname('YeniAd', 'guest_user_locked', Date.now(), true)
      ).rejects.toThrow('guest_nickname_locked');

      await expect(
        profileDO.setNickname('YeniAd', 'guest_user_locked', Date.now())
      ).rejects.toThrow('guest_nickname_locked');
    });

    it('10. Google bağlama: isGuest: false ile getProfile çağrıldığında is_guest = 0 olur', async () => {
      const ctx = createMockCtx();
      const env = createEnv();
      const profileDO = new UserProfile(ctx, env);

      const guestProfile = await profileDO.getProfile('user_to_link', 0, true);
      expect(guestProfile.isGuest).toBe(true);

      // Google hesabı bağlandı
      const linkedProfile = await profileDO.getProfile('user_to_link', 0, false);
      expect(linkedProfile.isGuest).toBe(false);
      // M-#### adı başlangıçta korunur
      expect(linkedProfile.nickname).toBe(guestProfile.nickname);
      expect(linkedProfile.isSystemNickname).toBe(true);
    });

    it('11. (USER ADDITION 1) Tek yönlü misafirlik: google\'a bağlanmış, özel adı olan profil + anonim token → ad değişmez', async () => {
      const ctx = createMockCtx();
      const env = createEnv();
      const profileDO = new UserProfile(ctx, env);
      (profileDO as any).ensureSchema();

      // Google'a bağlanmış ve özel ad seçmiş profil
      ctx.storage.sql.exec(
        `INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, is_guest, is_system_nickname, nickname_updated_at)
         VALUES ('user_linked_custom', 'OzelAdim123', 100, 0, 0, 0, 0, 1000, 'classic', 0, 0, 1000)`
      );

      // Eski veya süresi dolmamış anonim token geldi (isGuest: true)
      const profile = await profileDO.getProfile('user_linked_custom', 0, true);
      // isGuest bayrağı asla tekrar 1 olamaz!
      expect(profile.isGuest).toBe(false);
      // Takma ad kesinlikle M-#### ile ezilmez!
      expect(profile.nickname).toBe('OzelAdim123');
    });

    it('12. Google\'a bağlanan kullanıcının ilk özel ad seçimi kota harcamaz; sonrasında 24 saatte 2 değişiklik hakkı uygulanır', async () => {
      const ctx = createMockCtx();
      const env = createEnv();
      const profileDO = new UserProfile(ctx, env);

      // Misafir olarak başla
      const guest = await profileDO.getProfile('user_cooldown_test', 0, true);
      expect(guest.isSystemNickname).toBe(true);

      // Google ile bağla
      await profileDO.getProfile('user_cooldown_test', 0, false);

      const t0 = 100_000_000;
      // 1. İlk özel ad seçimi: cooldown baypas edilir ve kotaya sayılmaz
      const res1 = await profileDO.setNickname('IlkOzelAdim', 'user_cooldown_test', t0, false);
      expect(res1.ok).toBe(true);
      expect(res1.nickname).toBe('IlkOzelAdim');

      const afterRes1 = await profileDO.getProfile('user_cooldown_test');
      expect(afterRes1.nickname).toBe('IlkOzelAdim');
      expect(afterRes1.isSystemNickname).toBe(false);

      // 2. 1 saat sonra (t0 + 3600_000) 1. değişiklik serbesttir
      const t1 = t0 + 3600_000;
      const res2 = await profileDO.setNickname('IkinciOzelAdim', 'user_cooldown_test', t1, false);
      expect(res2.ok).toBe(true);
      expect(res2.nickname).toBe('IkinciOzelAdim');

      // 3. 2 saat sonra (t0 + 7200_000) 2. değişiklik serbesttir
      const t2 = t0 + 7200_000;
      const res3 = await profileDO.setNickname('UcuncuOzelAdim', 'user_cooldown_test', t2, false);
      expect(res3.ok).toBe(true);
      expect(res3.nickname).toBe('UcuncuOzelAdim');

      // 4. 3 saat sonra (t0 + 10800_000) 3. değişiklik denenirse cooldown'a takılır
      await expect(
        profileDO.setNickname('DorduncuOzelAdim', 'user_cooldown_test', t0 + 10800_000, false)
      ).rejects.toThrow('nickname_cooldown');

      // 5. 1. değişikliğin üzerinden 24 saat + 1 sn sonra (t1 + 86401_000) değişiklik serbesttir
      const res4 = await profileDO.setNickname(
        'DorduncuOzelAdim',
        'user_cooldown_test',
        t1 + 86401_000,
        false
      );
      expect(res4.ok).toBe(true);
      expect(res4.nickname).toBe('DorduncuOzelAdim');
    });

    it('13. Şema değişikliğinden ÖNCE oluşturulmuş Google kullanıcısı (Sevbans): ensureSchema sonrası Google token ile getProfile çağrılınca nickname "Sevbans" AYNEN kalır, Leaderboard değişmez, is_guest=0 ve is_system_nickname=0 olur', async () => {
      const ctx = createMockCtx();
      const updateNicknameSpy = vi.fn();
      const env = createEnv({
        LEADERBOARD: {
          get: () => ({ updateNickname: updateNicknameSpy }),
          idFromName: () => 'global_id',
        } as any,
      });

      // 1. Şema değişikliğinden ÖNCEKİ tabloyu oluştur (is_guest ve is_system_nickname sütunları YOK!)
      ctx.storage.sql.exec(`
        CREATE TABLE profiles (
          uid TEXT PRIMARY KEY,
          nickname TEXT,
          coins INTEGER NOT NULL,
          played INTEGER NOT NULL DEFAULT 0,
          won INTEGER NOT NULL DEFAULT 0,
          lost INTEGER NOT NULL DEFAULT 0,
          correct_answers INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          equipped_frame TEXT NOT NULL DEFAULT 'classic',
          energy INTEGER NOT NULL DEFAULT 5,
          energy_updated_at INTEGER NOT NULL DEFAULT 0,
          nickname_updated_at INTEGER NOT NULL DEFAULT 0
        );
        INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, energy, energy_updated_at, nickname_updated_at)
        VALUES ('u_sevbans', 'Sevbans', 150, 5, 3, 2, 10, 1000, 'classic', 5, 0, 500);
      `);

      const profileDO = new UserProfile(ctx, env);

      // 2. Google token ile getProfile çağrılır (isGuest: false)
      const profile = await profileDO.getProfile('u_sevbans', 0, false);

      // Beklenenler:
      // a) Takma ad AYNEN kalmalı
      expect(profile.nickname).toBe('Sevbans');
      // b) is_guest = 0 ve isSystemNickname = 0 olmalı
      expect(profile.isGuest).toBe(false);
      expect(profile.isSystemNickname).toBe(false);
      // c) Leaderboard güncellemesi HİÇ çağrılmamalı
      expect(updateNicknameSpy).not.toHaveBeenCalled();

      // d) DB'deki değerler doğrudan doğrulanır
      const row = ctx.storage.sql
        .exec<any>('SELECT is_guest, is_system_nickname, nickname FROM profiles WHERE uid = ?', 'u_sevbans')
        .one();
      expect(row.is_guest).toBe(0);
      expect(row.is_system_nickname).toBe(0);
      expect(row.nickname).toBe('Sevbans');
    });

    it('14. Şema değişikliğinden ÖNCE oluşturulmuş eski anonim profil (EskiAnonim): ensureSchema sonrası anonim token ile getProfile çağrılınca M-#### olur, Leaderboard güncellenir', async () => {
      const ctx = createMockCtx();
      const updateNicknameSpy = vi.fn();
      const env = createEnv({
        LEADERBOARD: {
          get: () => ({ updateNickname: updateNicknameSpy }),
          idFromName: () => 'global_id',
        } as any,
      });

      // 1. Şema değişikliğinden ÖNCEKİ tabloyu oluştur (is_guest ve is_system_nickname sütunları YOK!)
      ctx.storage.sql.exec(`
        CREATE TABLE profiles (
          uid TEXT PRIMARY KEY,
          nickname TEXT,
          coins INTEGER NOT NULL,
          played INTEGER NOT NULL DEFAULT 0,
          won INTEGER NOT NULL DEFAULT 0,
          lost INTEGER NOT NULL DEFAULT 0,
          correct_answers INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          equipped_frame TEXT NOT NULL DEFAULT 'classic',
          energy INTEGER NOT NULL DEFAULT 5,
          energy_updated_at INTEGER NOT NULL DEFAULT 0,
          nickname_updated_at INTEGER NOT NULL DEFAULT 0
        );
        INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, energy, energy_updated_at, nickname_updated_at)
        VALUES ('u_old_anon', 'EskiAnonim', 150, 5, 3, 2, 10, 1000, 'classic', 5, 0, 500);
      `);

      const profileDO = new UserProfile(ctx, env);

      // 2. Anonim token ile getProfile çağrılır (isGuest: true)
      const profile = await profileDO.getProfile('u_old_anon', 0, true);

      // Beklenenler:
      // a) Takma ad M-#### kalıbına dönüşmeli
      expect(profile.nickname).toMatch(/^M-[1-9]\d{3}$/);
      expect(profile.nickname).not.toBe('EskiAnonim');
      // b) isGuest = true ve isSystemNickname = true olmalı
      expect(profile.isGuest).toBe(true);
      expect(profile.isSystemNickname).toBe(true);
      // c) Leaderboard güncellemesi çağrılmış olmalı
      expect(updateNicknameSpy).toHaveBeenCalledWith('u_old_anon', profile.nickname);

      // d) DB'deki değerler doğrulanır
      const row = ctx.storage.sql
        .exec<any>('SELECT is_guest, is_system_nickname, nickname FROM profiles WHERE uid = ?', 'u_old_anon')
        .one();
      expect(row.is_guest).toBe(1);
      expect(row.is_system_nickname).toBe(1);
      expect(row.nickname).toBe(profile.nickname);
    });

    it('15. Şema değişikliğinden ÖNCE oluşturulmuş Google kullanıcısı (Sevbans) göç sonrası 2. hakkını kullanabilir, 3. değişiklikte cooldown uygulanır', async () => {
      const ctx = createMockCtx();
      const env = createEnv();

      const tLastUpdated = 1_000_000_000;
      // Eski sistemde 1 saat önce adını güncellemiş bir Google kullanıcısı
      ctx.storage.sql.exec(`
        CREATE TABLE profiles (
          uid TEXT PRIMARY KEY,
          nickname TEXT,
          coins INTEGER NOT NULL,
          played INTEGER NOT NULL DEFAULT 0,
          won INTEGER NOT NULL DEFAULT 0,
          lost INTEGER NOT NULL DEFAULT 0,
          correct_answers INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          equipped_frame TEXT NOT NULL DEFAULT 'classic',
          energy INTEGER NOT NULL DEFAULT 5,
          energy_updated_at INTEGER NOT NULL DEFAULT 0,
          nickname_updated_at INTEGER NOT NULL DEFAULT 0
        );
        INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, energy, energy_updated_at, nickname_updated_at)
        VALUES ('u_sevbans_cooldown', 'Sevbans', 200, 10, 8, 2, 25, 500, 'classic', 5, 0, ${tLastUpdated});
      `);

      const profileDO = new UserProfile(ctx, env);
      await profileDO.getProfile('u_sevbans_cooldown', 0, false, tLastUpdated + 3600_000);

      // Göç sonrası: Kullanıcının 1 hakkı kullanılmış sayılır, 2. hakkı vardır -> başarılı olur!
      const res1 = await profileDO.setNickname(
        'Sevbans2',
        'u_sevbans_cooldown',
        tLastUpdated + 3600_000,
        false
      );
      expect(res1.ok).toBe(true);
      expect(res1.nickname).toBe('Sevbans2');

      // 2 hak dolduktan sonra hemen yeni ad denenirse cooldown uygulanır
      await expect(
        profileDO.setNickname('Sevbans3', 'u_sevbans_cooldown', tLastUpdated + 3600_000 + 1000, false)
      ).rejects.toThrow('nickname_cooldown');

      // İlk eski değişikliğin üzerinden 24 saat 1 saniye sonra tekrar serbesttir
      const res2 = await profileDO.setNickname(
        'Sevbans3',
        'u_sevbans_cooldown',
        tLastUpdated + 86401_000,
        false
      );
      expect(res2.ok).toBe(true);
      expect(res2.nickname).toBe('Sevbans3');
    });

    it('16. getProfile isGuest parametresi verilmediğinde (undefined) misafir dönüşümü asla tetiklenmez', async () => {
      const ctx = createMockCtx();
      const updateNicknameSpy = vi.fn();
      const env = createEnv({
        LEADERBOARD: {
          get: () => ({ updateNickname: updateNicknameSpy }),
          idFromName: () => 'global_id',
        } as any,
      });

      ctx.storage.sql.exec(`
        CREATE TABLE profiles (
          uid TEXT PRIMARY KEY,
          nickname TEXT,
          coins INTEGER NOT NULL,
          played INTEGER NOT NULL DEFAULT 0,
          won INTEGER NOT NULL DEFAULT 0,
          lost INTEGER NOT NULL DEFAULT 0,
          correct_answers INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          equipped_frame TEXT NOT NULL DEFAULT 'classic',
          energy INTEGER NOT NULL DEFAULT 5,
          energy_updated_at INTEGER NOT NULL DEFAULT 0,
          nickname_updated_at INTEGER NOT NULL DEFAULT 0
        );
        INSERT INTO profiles (uid, nickname, coins, played, won, lost, correct_answers, created_at, equipped_frame, energy, energy_updated_at, nickname_updated_at)
        VALUES ('u_internal_call', 'OrijinalAd', 100, 0, 0, 0, 0, 1000, 'classic', 5, 0, 0);
      `);

      const profileDO = new UserProfile(ctx, env);

      // isGuest verilmedi (undefined)
      const profile = await profileDO.getProfile('u_internal_call');
      expect(profile.nickname).toBe('OrijinalAd');
      expect(updateNicknameSpy).not.toHaveBeenCalled();
    });
  });

  describe('Economy Ledger (economy_ledger)', () => {
    it('1. Tüm jeton ve enerji akışları beklenen reason, delta ve balance_after ile deftere yazılır', async () => {
      const ctx = createMockCtx();
      const env = {
        ENERGY_ENABLED: 'true',
        AD_LEGACY_CLAIM_ENABLED: 'true',
      } as unknown as Env;
      const profileDO = new UserProfile(ctx, env);
      const uid = 'ledger_flows_user';
      const t0 = Date.now();

      // 1) start_grant (+100 coins)
      await profileDO.getProfile(uid, 12, false, t0);

      // 2) match_win (+30 -> 130) & match_loss (+5 -> 135) & match_disconnect_win (+30 -> 165)
      await profileDO.applyMatchReward({ uid, matchId: 'm_win_1', outcome: 'win' });
      await profileDO.applyMatchReward({ uid, matchId: 'm_loss_1', outcome: 'loss' });
      await profileDO.applyMatchReward({
        uid,
        matchId: 'm_disc_1',
        outcome: 'win_by_opponent_disconnect',
      });

      // 3) energy_spend (-1 -> 4) & energy_refund (+1 -> 5)
      await profileDO.spendEnergy({ matchId: 'm_energy_1', uid, nowMs: t0 + 1000 });
      await profileDO.refundEnergy({ matchId: 'm_energy_1', uid, nowMs: t0 + 2000 });

      // 4) issueSoloTicket (energy_spend -1 -> 4) & solo_win (+30 -> 195)
      const ticket = await profileDO.issueSoloTicket(uid, t0 + 3000);
      await profileDO.applyBotMatchReward({
        uid,
        ticketId: ticket.ticketId!,
        matchId: ticket.matchId!,
        outcome: 'win',
        myScore: 2,
        oppScore: 0,
        correctAnswers: 4,
        endedBy: 'normal',
        nowMs: t0 + 30_000,
      });

      // 5) powerup_spend (-30 -> 165) & powerup_refund (+30 -> 195)
      await profileDO.spendCoins({
        matchId: 'm_pu_1',
        powerup: 'extra_time',
        amount: 30,
        uid,
      });
      await profileDO.refundPowerup({
        matchId: 'm_pu_1',
        powerup: 'extra_time',
        amount: 30,
        uid,
      });

      // 6) store_purchase ('gear' = -150 -> 54)
      await profileDO.purchaseItem('gear', uid, 12);

      // 7) energy_purchase ('one': -30 coins -> 24, +1 energy -> 6)
      await profileDO.spendEnergy({ matchId: 'm_energy_2', uid, nowMs: t0 + 31_000 }); // 8 -> 7
      await profileDO.spendEnergy({ matchId: 'm_energy_3', uid, nowMs: t0 + 31_100 }); // 7 -> 6
      await profileDO.spendEnergy({ matchId: 'm_energy_4', uid, nowMs: t0 + 31_200 }); // 6 -> 5
      await profileDO.purchaseEnergy({ pack: 'one', uid, nowMs: t0 + 32_000 }); // coins: 54 -> 24, energy: 5 -> 6

      // 8) ad_reward_coins (+15 -> 90) & ad_reward_energy (+1 -> 5)
      await profileDO.claimAdReward({
        type: 'coins',
        claimId: 'claim_coins_1',
        uid,
        nowMs: t0 + 33_000,
      });
      await profileDO.claimAdReward({
        type: 'energy',
        claimId: 'claim_energy_1',
        uid,
        nowMs: t0 + 100_000,
      });

      // 9) admin_grant (+50 coins -> 140, energy -> 3 => -2)
      await profileDO.adminGrant({ uid, coins: 50, energy: 3 });

      const rows = ctx.storage.sql
        .exec<{
          currency: string;
          delta: number;
          balance_after: number;
          reason: string;
          ref_id: string | null;
        }>('SELECT currency, delta, balance_after, reason, ref_id FROM economy_ledger ORDER BY id ASC')
        .toArray();

      expect(rows.map((r) => [r.currency, r.delta, r.balance_after, r.reason])).toEqual([
        ['coins', 100, 100, 'start_grant'],
        ['coins', 24, 124, 'match_win'],
        ['coins', 20, 144, 'first_win_bonus'],
        ['energy', 1, 7, 'energy_win_refund'],
        ['coins', 12, 156, 'match_loss'],
        ['coins', 24, 180, 'match_disconnect_win'],
        ['energy', 1, 8, 'energy_win_refund'],
        ['energy', -1, 7, 'energy_spend'],
        ['energy', 1, 8, 'energy_refund'],
        ['energy', -1, 7, 'energy_spend'],
        ['coins', 24, 204, 'solo_win'],
        ['energy', 1, 8, 'energy_win_refund'],
        ['coins', -30, 174, 'powerup_spend'],
        ['coins', 30, 204, 'powerup_refund'],
        ['coins', -150, 54, 'store_purchase'],
        ['energy', -1, 7, 'energy_spend'],
        ['energy', -1, 6, 'energy_spend'],
        ['energy', -1, 5, 'energy_spend'],
        ['coins', -30, 24, 'energy_purchase'],
        ['energy', 1, 6, 'energy_purchase'],
        ['coins', 20, 44, 'ad_store_coins'],
        ['coins', 50, 94, 'admin_grant'],
        ['energy', -3, 3, 'admin_grant'],
      ]);
    });

    it('2. retired_frame_refund deftere yazılır', async () => {
      const ctx = createMockCtx();
      const env = {
        ENERGY_ENABLED: 'true',
        AD_LEGACY_CLAIM_ENABLED: 'true',
      } as unknown as Env;
      const profileDO = new UserProfile(ctx, env);
      const uid = 'ledger_retired_user';

      await profileDO.getProfile(uid, 12, false, 1_700_000_000_000);
      ctx.storage.sql.exec(
        "INSERT INTO owned_items (item_id, purchased_at) VALUES ('mint', 1000)"
      );

      const mig = await profileDO.migrateRetiredFrames(uid, 12);
      expect(mig?.refundedCoins).toBe(100);

      const rows = ctx.storage.sql
        .exec(
          "SELECT currency, delta, balance_after, reason, ref_id FROM economy_ledger WHERE reason = 'retired_frame_refund'"
        )
        .toArray();
      expect(rows).toEqual([
        {
          currency: 'coins',
          delta: 100,
          balance_after: 200,
          reason: 'retired_frame_refund',
          ref_id: 'mint',
        },
      ]);
    });

    it('3. Idempotency ve delta=0: aynı matchId/claimId ikinci kez yazılmaz, delta=0 kaydedilmez', async () => {
      const ctx = createMockCtx();
      const env = {
        ENERGY_ENABLED: 'true',
        AD_LEGACY_CLAIM_ENABLED: 'true',
      } as unknown as Env;
      const profileDO = new UserProfile(ctx, env);
      const uid = 'ledger_idem_user';
      const t0 = Date.now();

      await profileDO.getProfile(uid, 12, false, t0);

      // Aynı matchId iki kez
      await profileDO.applyMatchReward({ uid, matchId: 'idem_m1', outcome: 'win' });
      await profileDO.applyMatchReward({ uid, matchId: 'idem_m1', outcome: 'win' });

      // delta=0: loss_by_disconnect (0 jeton) ve solo_forfeit (0 jeton)
      await profileDO.applyMatchReward({
        uid,
        matchId: 'zero_disc_loss',
        outcome: 'loss_by_disconnect',
      });
      const ticket = await profileDO.issueSoloTicket(uid, t0 + 1000);
      await profileDO.applyBotMatchReward({
        uid,
        ticketId: ticket.ticketId!,
        matchId: ticket.matchId!,
        outcome: 'forfeit',
        myScore: 0,
        oppScore: 0,
        correctAnswers: 0,
        endedBy: 'forfeit',
        nowMs: t0 + 5000,
      });

      // Aynı claimId iki kez
      await profileDO.claimAdReward({
        type: 'coins',
        claimId: 'idem_claim_1',
        uid,
        nowMs: t0 + 6000,
      });
      await profileDO.claimAdReward({
        type: 'coins',
        claimId: 'idem_claim_1',
        uid,
        nowMs: t0 + 7000,
      });

      const rows = ctx.storage.sql
        .exec('SELECT reason, delta, ref_id FROM economy_ledger ORDER BY id ASC')
        .toArray();
      expect(rows).toEqual([
        { reason: 'start_grant', delta: 100, ref_id: uid },
        { reason: 'match_win', delta: 24, ref_id: 'idem_m1' },
        { reason: 'first_win_bonus', delta: 20, ref_id: 'idem_m1' },
        { reason: 'energy_win_refund', delta: 1, ref_id: 'idem_m1' },
        { reason: 'energy_spend', delta: -1, ref_id: ticket.matchId },
        { reason: 'ad_store_coins', delta: 20, ref_id: 'idem_claim_1' },
      ]);
    });

    it('4. Atomiklik: transaction içinde hata fırlarsa defter satırı da rollback olur', async () => {
      const ctx = createMockCtx();
      const env = {
        ENERGY_ENABLED: 'true',
        AD_LEGACY_CLAIM_ENABLED: 'true',
      } as unknown as Env;
      const profileDO = new UserProfile(ctx, env);
      const uid = 'ledger_atomic_user';

      await profileDO.getProfile(uid, 12, false, 1_700_000_000_000);
      const countBefore = ctx.storage.sql
        .exec<{ c: number }>('SELECT COUNT(*) AS c FROM economy_ledger')
        .toArray()[0].c;

      expect(() => {
        (profileDO as any).runInTransaction(() => {
          (profileDO as any).recordLedgerEntry(
            'coins',
            999,
            1099,
            'admin_grant',
            'should_rollback',
            1_700_000_000_000
          );
          throw new Error('forced_tx_failure');
        });
      }).toThrow('forced_tx_failure');

      const countAfter = ctx.storage.sql
        .exec<{ c: number }>('SELECT COUNT(*) AS c FROM economy_ledger')
        .toArray()[0].c;
      expect(countAfter).toBe(countBefore);
    });

    it('5. Budama: 90 günden eski kayıtlar silinir, yenisi kalır ve bakiye etkilenmez', async () => {
      const ctx = createMockCtx();
      const env = {
        ENERGY_ENABLED: 'true',
        AD_LEGACY_CLAIM_ENABLED: 'true',
      } as unknown as Env;
      const profileDO = new UserProfile(ctx, env);
      const uid = 'ledger_prune_user';
      const nowMs = 1_710_000_000_000;
      const ninetyOneDaysAgo = nowMs - 91 * 24 * 60 * 60 * 1000;
      const tenDaysAgo = nowMs - 10 * 24 * 60 * 60 * 1000;

      await profileDO.getProfile(uid, 12, false, nowMs);
      ctx.storage.sql.exec(
        "INSERT INTO economy_ledger (currency, delta, balance_after, reason, ref_id, created_at) VALUES ('coins', 30, 130, 'match_win', 'old_91d', ?)",
        ninetyOneDaysAgo
      );
      ctx.storage.sql.exec(
        "INSERT INTO economy_ledger (currency, delta, balance_after, reason, ref_id, created_at) VALUES ('coins', 30, 160, 'match_win', 'recent_10d', ?)",
        tenDaysAgo
      );

      // Günlük budamayı tetikle
      await profileDO.claimAdReward({
        type: 'coins',
        claimId: 'prune_trigger_claim',
        uid,
        nowMs,
      });

      const refs = ctx.storage.sql
        .exec<{ ref_id: string | null }>('SELECT ref_id FROM economy_ledger')
        .toArray()
        .map((r) => r.ref_id);

      expect(refs).not.toContain('old_91d');
      expect(refs).toContain('recent_10d');
      expect(refs).toContain('prune_trigger_claim');

      const prof = await profileDO.getProfile(uid, 12, false, nowMs + 1000);
      expect(prof.coins).toBe(120);
    });

    it('6. GET /admin/ledger: yetkisiz 401 döner, yetkili son N satır ve toplamları döner', async () => {
      const ctx = createMockCtx();
      const env = {
        ALLOW_DEV_AUTH: 'true',
        ADMIN_TOKEN: 'secret-admin-token-123',
        ENERGY_ENABLED: 'true',
        USER_PROFILE: {
          idFromName: (name: string) => name,
          get: () => profileDO,
        },
      } as unknown as Env;
      const profileDO = new UserProfile(ctx, env);

      await profileDO.getProfile('admin_ledger_u1', 12, false);
      await profileDO.applyMatchReward({
        uid: 'admin_ledger_u1',
        matchId: 'm_adm_1',
        outcome: 'win',
      });

      const unauthRes = await worker.fetch(
        new Request('http://127.0.0.1/admin/ledger?uid=admin_ledger_u1'),
        env
      );
      expect(unauthRes.status).toBe(401);

      const authRes = await worker.fetch(
        new Request('http://127.0.0.1/admin/ledger?uid=admin_ledger_u1&limit=10', {
          headers: { Authorization: 'Bearer secret-admin-token-123' },
        }),
        env
      );
      expect(authRes.status).toBe(200);
      const body = (await authRes.json()) as any;
      expect(body.uid).toBe('admin_ledger_u1');
      expect(body.totals).toEqual({ coins: 144, energy: 1 });
      expect(body.entries.length).toBe(4);
      expect(body.entries[0].reason).toBe('energy_win_refund');
      expect(body.entries[1].reason).toBe('first_win_bonus');
      expect(body.entries[2].reason).toBe('match_win');
      expect(body.entries[3].reason).toBe('start_grant');
    });
  });
});

