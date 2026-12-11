import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import test from 'node:test';
import assert from 'node:assert/strict';

function page() {
  const elements = new Map();
  const events = {};
  const requests = [];
  const element = () => ({ hidden: false, disabled: false, textContent: '', value: '',
    append() {}, replaceChildren() {}, play: async () => {}, classList: { add() {} } });
  const document = { hidden: false, documentElement: element(),
    getElementById(id) { if (!elements.has(id)) elements.set(id, element()); return elements.get(id); },
    createElement: element, addEventListener(name, callback) { events[name] = callback; } };
  class Recorder {
    static isTypeSupported() { return true; }
    state = 'inactive';
    start() { this.state = 'recording'; }
    stop() { this.state = 'inactive'; queueMicrotask(() => this.onstop?.()); }
  }
  const window = { MediaRecorder: Recorder, addEventListener(name, callback) { events[name] = callback; } };
  const navigator = { mediaDevices: { getUserMedia() { return new Promise(resolve => requests.push(resolve)); } } };
  vm.runInNewContext(readFileSync(new URL('../SupportWeb/feedback.js', import.meta.url), 'utf8'),
    { window, document, navigator, MediaRecorder: Recorder, Blob, File, URL,
      setTimeout: () => 0, clearTimeout() {}, setInterval: () => 0, clearInterval() {} });
  const stream = () => { const track = { stopped: 0, stop() { this.stopped++; } }; return { track, getTracks() { return [track]; } }; };
  return { elements, requests, window, stream, events };
}

test('canceled permission result cannot replace the next recording or reset its controls', async () => {
  const p = page();
  const first = p.elements.get('audio').onclick();
  p.elements.get('cancel').onclick();
  const second = p.elements.get('audio').onclick();
  const current = p.stream(); p.requests[1](current); await second;
  const stale = p.stream(); p.requests[0](stale); await first;
  assert.equal(stale.track.stopped, 1);
  assert.equal(current.track.stopped, 0);
  assert.equal(p.elements.get('stop').disabled, false);
  p.window.kikoCleanup();
  await Promise.resolve();
  assert.equal(current.track.stopped, 1);
});

test('leaving the document releases a recording without attaching canceled data', async () => {
  const p = page(); const recording = p.elements.get('video').onclick();
  const current = p.stream(); p.requests[0](current); await recording;
  p.events.pagehide(); await Promise.resolve();
  assert.equal(current.track.stopped, 1);
  assert.equal(p.elements.get('preview').srcObject, null);
  assert.equal(p.elements.get('audio').disabled, false);
});
