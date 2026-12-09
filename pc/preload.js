// QLEAR PC: 숨은 창(문제 은행 엔진 bank.html?in=pc) 안에서 돈다. 폴더의 PDF를 필요할 때만 읽는 파일 모양으로 엔진에 넘기고, 진행 상황을 메인으로 보낸다.
const { ipcRenderer } = require('electron');
const fs = require('fs');
const path = require('path');
const SKIP = /^(\$|\.|node_modules$|AppData$|Windows$|Program Files)/i;

function walk(root) {
  const out = [];
  const go = (dir, rel, depth) => {
    let ents = [];
    try { ents = fs.readdirSync(dir, { withFileTypes: true }); } catch (e) { return; }
    for (const e of ents) {
      if (SKIP.test(e.name)) continue;
      const full = path.join(dir, e.name), r = rel ? rel + '/' + e.name : e.name;
      if (e.isDirectory()) { if (depth < 5) go(full, r, depth + 1); }
      else if (/\.pdf$/i.test(e.name)) out.push({ full, rel: r });
      if (out.length >= 2000) return;
    }
  };
  go(root, '', 0);
  return out;
}

function lazyFile(full) {
  let st = null; try { st = fs.statSync(full); } catch (e) {}
  return {
    name: path.basename(full), size: st ? st.size : 0, lastModified: st ? st.mtimeMs : 0, type: 'application/pdf',
    arrayBuffer: async () => { const b = await fs.promises.readFile(full); return b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength); }
  };
}

window.QLEAR_PC = { version: require('./package.json').version };
window.QLEAR_PC_START = (folder) => {
  const top = path.basename(folder);
  const files = walk(folder).map(f => ({ path: (top + '/' + f.rel).normalize('NFC'), file: lazyFile(f.full) }));
  if (!window.QLBANK_MSG) return -1;
  window.QLBANK_MSG({ type: 'qlbank-start', hint: null, handle: null, files });
  return files.length;
};
addEventListener('message', e => { const d = e.data; if (d && d.type === 'qlbank-status') ipcRenderer.send('qlear-status', d); });
