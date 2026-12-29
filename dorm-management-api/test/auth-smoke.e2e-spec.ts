import { describe, it, expect } from 'vitest';

const BASE_URL = process.env.API_URL ?? 'http://localhost:3000';
const EMAIL = process.env.ADMIN_EMAIL ?? 'admin@dorm.edu';
const PASSWORD = process.env.ADMIN_PASSWORD ?? 'Admin@12345';

describe('Dormitory API Auth & Smoke', () => {
  it('rejects unauthenticated requests to protected routes', async () => {
    const res = await fetch(`${BASE_URL}/dormitory/buildings`);
    expect(res.status).toBe(401);
  });

  it('completes login, refresh, logout, and revokes old refresh token', async () => {
    const loginRes = await fetch(`${BASE_URL}/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: EMAIL, password: PASSWORD }),
    });
    expect([200, 201]).toContain(loginRes.status);
    const loginData = (await loginRes.json()) as {
      accessToken: string;
      refreshToken: string;
    };
    expect(loginData.accessToken).toBeTruthy();
    expect(loginData.refreshToken).toBeTruthy();

    const buildingsRes = await fetch(`${BASE_URL}/dormitory/buildings`, {
      headers: { Authorization: `Bearer ${loginData.accessToken}` },
    });
    expect(buildingsRes.status).toBe(200);

    const refreshRes = await fetch(`${BASE_URL}/auth/refresh`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refreshToken: loginData.refreshToken }),
    });
    expect([200, 201]).toContain(refreshRes.status);
    const refreshed = (await refreshRes.json()) as {
      accessToken: string;
      refreshToken: string;
    };
    expect(refreshed.accessToken).toBeTruthy();

    const logoutRes = await fetch(`${BASE_URL}/auth/logout`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${refreshed.accessToken}` },
    });
    expect([200, 201]).toContain(logoutRes.status);

    const revokedRes = await fetch(`${BASE_URL}/auth/refresh`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refreshToken: loginData.refreshToken }),
    });
    expect(revokedRes.status).toBe(401);
  });
});
