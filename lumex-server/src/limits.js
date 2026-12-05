'use strict';

/**
 * Limitadores em memória (sem dependências externas).
 *
 * LoginLimiter  - bloqueia um IP após N falhas de login dentro de uma janela.
 * RateLimiter   - janela deslizante simples (N requisições por janela) por chave.
 */

const SWEEP_INTERVAL_MS = 5 * 60 * 1000;

class LoginLimiter {
  constructor({ maxFails = 5, windowMs = 15 * 60 * 1000, lockMs = 15 * 60 * 1000, now = Date.now } = {}) {
    this.maxFails = maxFails;
    this.windowMs = windowMs;
    this.lockMs = lockMs;
    this.now = now;
    this.entries = new Map();
    const timer = setInterval(() => this.sweep(), SWEEP_INTERVAL_MS);
    if (timer.unref) timer.unref();
  }

  /** Retorna 0 se liberado, ou os segundos restantes de bloqueio. */
  retryAfter(key) {
    const e = this.entries.get(key);
    if (!e || !e.lockedUntil) return 0;
    const left = e.lockedUntil - this.now();
    if (left <= 0) {
      this.entries.delete(key);
      return 0;
    }
    return Math.ceil(left / 1000);
  }

  fail(key) {
    const t = this.now();
    let e = this.entries.get(key);
    if (!e || t - e.firstAt > this.windowMs) {
      e = { fails: 0, firstAt: t, lockedUntil: 0 };
      this.entries.set(key, e);
    }
    e.fails += 1;
    if (e.fails >= this.maxFails) {
      e.lockedUntil = t + this.lockMs;
    }
  }

  success(key) {
    this.entries.delete(key);
  }

  sweep() {
    const t = this.now();
    for (const [key, e] of this.entries) {
      const expired = e.lockedUntil ? e.lockedUntil <= t : t - e.firstAt > this.windowMs;
      if (expired) this.entries.delete(key);
    }
  }
}

class RateLimiter {
  /**
   * @param {number} max       requisições permitidas por janela (0 = desativado)
   * @param {number} windowMs  tamanho da janela
   */
  constructor({ max = 300, windowMs = 60 * 1000, now = Date.now } = {}) {
    this.max = max;
    this.windowMs = windowMs;
    this.now = now;
    this.buckets = new Map();
    this.lastWarn = new Map();
    const timer = setInterval(() => this.sweep(), SWEEP_INTERVAL_MS);
    if (timer.unref) timer.unref();
  }

  allow(key) {
    if (!this.max) return true;
    const t = this.now();
    let b = this.buckets.get(key);
    if (!b || t - b.start >= this.windowMs) {
      b = { start: t, count: 0 };
      this.buckets.set(key, b);
    }
    b.count += 1;
    return b.count <= this.max;
  }

  /** true no máximo uma vez por janela por chave (para não inundar o log). */
  shouldWarn(key) {
    const t = this.now();
    const last = this.lastWarn.get(key) || 0;
    if (t - last < this.windowMs) return false;
    this.lastWarn.set(key, t);
    return true;
  }

  sweep() {
    const t = this.now();
    for (const [key, b] of this.buckets) {
      if (t - b.start >= this.windowMs) this.buckets.delete(key);
    }
    for (const [key, last] of this.lastWarn) {
      if (t - last >= this.windowMs) this.lastWarn.delete(key);
    }
  }
}

/** Extrai o IP de call.getPeer() do grpc-js ("ipv4:1.2.3.4:5678", "ipv6:[::1]:80"). */
function peerIp(peer) {
  const s = String(peer || '');
  const m = /^ipv6:\[(.+)\]:\d+$/.exec(s) || /^ipv4:([^:]+):\d+$/.exec(s);
  return m ? m[1] : s || 'unknown';
}

module.exports = { LoginLimiter, RateLimiter, peerIp };
