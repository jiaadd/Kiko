'use strict';
(() => {
  const $ = id => document.getElementById(id);
  const limit = 10 * 1024 * 1024;
  let files = [], streams = null, recorder = null, timer = null, deadline = null, generation = 0;
  let URLs = [];
  const notify = text => { $('status').textContent = text; };
  const bridge = (name, value) => window.webkit?.messageHandlers?.[name]?.postMessage(value);
  const resetTracks = () => { streams?.getTracks().forEach(track => track.stop()); streams = null; $('preview').srcObject = null; $('preview').hidden = true; };
  const resetTimer = () => { clearInterval(timer); clearTimeout(deadline); timer = deadline = null; $('recording').textContent = ''; };
  const controls = active => { $('audio').disabled = $('video').disabled = active; $('stop').disabled = $('cancel').disabled = !active; };
  const releaseURLs = () => { URLs.forEach(url => URL.revokeObjectURL(url)); URLs = []; };
  const render = () => {
    releaseURLs(); $('attachments').replaceChildren();
    files.forEach((file, index) => {
      const row = document.createElement('li'); const title = document.createElement('p'); title.textContent = file.name; row.append(title);
      if (/^(audio|video)\//.test(file.type)) { const media = document.createElement(file.type.startsWith('audio/') ? 'audio' : 'video'); const url = URL.createObjectURL(file); URLs.push(url); media.src = url; media.controls = true; media.playsInline = true; row.append(media); }
      const remove = document.createElement('button'); remove.type = 'button'; remove.textContent = 'Remove'; remove.onclick = () => { files.splice(index, 1); render(); }; row.append(remove); $('attachments').append(row);
    });
  };
  const add = additions => {
    const next = [...files, ...additions];
    if (next.length > 3 || next.reduce((sum, file) => sum + file.size, 0) > limit) { notify('Choose up to 3 attachments, no more than 10 MB in total.'); return; }
    if (additions.some(file => !/^(image|audio|video)\//.test(file.type) && file.type !== 'application/pdf')) { notify('Choose a photo, audio, video or PDF file.'); return; }
    files = next; render(); notify('');
  };
  const cleanup = () => { generation++; const active = recorder; recorder = null; if (active && active.state !== 'inactive') active.stop(); resetTracks(); resetTimer(); controls(false); };
  window.kikoCleanup = cleanup;
  window.kikoNativeResult = message => { $('send').disabled = false; notify(message); };
  const record = async video => {
    if (recorder && recorder.state !== 'inactive') return;
    if (!navigator.mediaDevices?.getUserMedia || !window.MediaRecorder) { notify('Recording is unavailable on this device. You can attach an existing file.'); return; }
    const attempt = ++generation; let cancelled = false; const chunks = []; controls(true);
    try {
      const stream = await navigator.mediaDevices.getUserMedia({audio: true, video});
      if (attempt !== generation || document.hidden) { stream.getTracks().forEach(track => track.stop()); if (attempt === generation) controls(false); return; }
      streams = stream;
      if (video) { $('preview').hidden = false; $('preview').srcObject = stream; await $('preview').play(); }
      if (attempt !== generation || document.hidden) { stream.getTracks().forEach(track => track.stop()); return; }
      const formats = video ? ['video/mp4','video/webm'] : ['audio/mp4','audio/webm'];
      const mime = formats.find(value => MediaRecorder.isTypeSupported(value));
      if (!mime) throw new Error('No supported recording format');
      const active = new MediaRecorder(stream, {mimeType: mime}); recorder = active;
      active.ondataavailable = event => { if (attempt !== generation) return; if (event.data?.size) chunks.push(event.data); if (chunks.reduce((sum, blob) => sum + blob.size, 0) > limit) { cancelled = true; if (active.state !== 'inactive') active.stop(); notify('This recording is too large. Please try a shorter one.'); } };
      active.onerror = () => { if (attempt !== generation) return; cleanup(); notify('Recording could not be completed. Please try again.'); };
      active.onstop = () => { if (attempt !== generation) return; const data = new Blob(chunks, {type: mime}); resetTracks(); resetTimer(); controls(false); recorder = null; if (!cancelled && data.size) add([new File([data], `feedback-${Date.now()}.${mime.includes('mp4') ? 'mp4' : 'webm'}`, {type: mime})]); };
      active.start(500); let elapsed = 0; $('recording').textContent = 'Recording · 0s'; timer = setInterval(() => { $('recording').textContent = `Recording · ${++elapsed}s`; }, 1000); deadline = setTimeout(() => { if (attempt === generation && active.state === 'recording') active.stop(); }, 60000);
    } catch (error) { if (attempt !== generation) return; cleanup(); notify(error.name === 'NotAllowedError' ? 'Camera or microphone access was denied. You can attach a file instead.' : 'Recording is unavailable. Please try again or attach a file.'); }
  };
  $('audio').onclick = () => record(false); $('video').onclick = () => record(true);
  $('stop').onclick = () => { if (recorder?.state === 'recording') recorder.stop(); };
  $('cancel').onclick = () => { cleanup(); notify('Recording canceled.'); };
  $('back').onclick = () => { cleanup(); releaseURLs(); bridge('entryClose', {}); };
  $('files').onchange = event => { add(Array.from(event.target.files || [])); event.target.value = ''; };
  const encode = file => new Promise((resolve, reject) => { const reader = new FileReader(); reader.onerror = reject; reader.onload = () => resolve(String(reader.result).split(',')[1]); reader.readAsDataURL(file); });
  $('send').onclick = async () => {
    const message = $('message').value.trim(); if (!message) { notify('Enter a message before sending.'); return; }
    if (recorder?.state === 'recording') { notify('Stop the recording before sending.'); return; }
    $('send').disabled = true;
    try { const attachments = await Promise.all(files.map(async file => ({name: file.name, type: file.type, data: await encode(file)}))); bridge('entryFeedback', {message, attachments}); }
    catch { $('send').disabled = false; notify('An attachment could not be read. Please try again.'); }
  };
  document.addEventListener('visibilitychange', () => { if (document.hidden) cleanup(); });
  window.addEventListener('pagehide', () => { cleanup(); releaseURLs(); });
  const raw = window.supportConfig?.url;
  try { const url = typeof raw === 'string' ? new URL(raw) : null; if (url?.protocol === 'https:' && url.hostname && !url.username && !url.password && !raw.includes('#{')) { window.location.replace(raw); return; } } catch {}
  document.documentElement.classList.add('local');
  $('form').hidden = false;
})();
