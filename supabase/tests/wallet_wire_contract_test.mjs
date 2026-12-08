// Cross-language schema check only; this does not compile or execute UIKit.
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const source = readFileSync(new URL('../../Kiko/Features/Wallet/WalletService.swift', import.meta.url), 'utf8');
const schema = readFileSync(new URL('../migrations/20261203042413_commerce_wallet.sql', import.meta.url), 'utf8');

test('native product and order use the server diamonds wire field', () => {
  for (const name of ['WalletProduct', 'WalletOrder']) {
    const body = source.split(`struct ${name}:`)[1].split('\nstruct ')[0];
    const keys = body.match(/enum CodingKeys[^\{]+\{([^}]+)\}/s)?.[1];
    const field = /let diamonds: Int/.test(body);
    assert.ok(field, `${name} must declare diamonds, as used by existing consumers`);
    assert.match(keys, /\bdiamonds\b/);
    assert.doesNotMatch(keys, /\bCoins\b/);
  }
  assert.match(schema, /'diamonds'/);
});
