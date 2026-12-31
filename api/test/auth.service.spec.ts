import { HttpsError } from '../src/common/errors';
import { NOW, makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
beforeEach(async () => { w = await makeWorld({ withGateway: false }); });

const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);

describe('Firebase-backed account check', () => {
  it('requires an existing PostgreSQL identity and reports admin membership', async () => {
    expect(await code(w.auth.me(undefined))).toBe('unauthenticated');
    expect(await code(w.auth.me('missing'))).toBe('unauthenticated');

    await w.identity.putUser({
      id: 'firebase-user', role: 'student', name: 'Sara Ali', email: 'sara@example.test',
      phone: '', suspended: false, createdAt: NOW,
    });
    expect(await w.auth.me('firebase-user')).toMatchObject({
      id: 'firebase-user', role: 'student', email: 'sara@example.test', admin: false,
    });
    await w.identity.addAdmin('firebase-user');
    expect((await w.auth.me('firebase-user')).admin).toBe(true);
  });
});
