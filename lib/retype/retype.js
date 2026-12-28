/* 다시 만들기 (12-28 원태 '문제 자르고, 내 문제 은행 양식으로 다시 만들어야', 카드 '모든 문제를 AI로', '구독되어 있는 클로드로 활용 하는게 나으려나'):
   Claude 프로젝트에서 문제를 글·수식으로 옮긴 파일(kind 'qlear-retype')을 넣으면, 책·쪽·번호가 같은 문제를 찾아 같은 글꼴·배치의 그림으로 다시 그려 바꿔 끼운다.
   앞뒤가 안 맞는 문제는 원본 그림을 그대로 쓰면서 [확인할 문제]에 모은다. 원본은 언제나 it.img0에 남는다.
   결과는 이 브라우저 IndexedDB 'qlear.rt'에만 저장.
   파일: { kind, v: 1, book, items: [{ p PDF 쪽, n 번호 (앱이 문항 코드 번호로 읽는 책은 [인쇄 번호, 코드 번호]), text, ch: [보기], figs: [{ u 그림, w, h (pt) }] }] }
   글 형식(text): 줄마다 한 문단. $…$ 수식 · $$…$$ 따로 한 줄 수식 · [상자]…[/상자] · [보기]…[/보기] · [그림1] · [오른쪽] 글 */
(function () {
const BASE = window.RT_BASE || 'lib/retype/', KATEX = 'lib/katex-0.16.47/';
const PT = 4, WPT = 235, W = WPT * PT;   /* 시험지 PDF 한 칸 폭(235pt)에 딱 맞춤, 1pt = 4px (다른 문제 그림과 같은 규격) */
/* 글꼴: 바꾸려면 파일을 lib/retype에 두고 여기만 고치면 됨. v가 달라지면 이미 넣은 문제도 저절로 새 글꼴로 다시 그림 (fs 글자 크기 pt · ks 수식 크기 비율) */
const FONT = { v: 'poor-story', ko: 'poor-story-korean.woff2', la: 'poor-story-latin.woff2', fs: 10.6, ks: 0.98 };
const RT = { recs: new Map(), items: [], stale: new Set() };

/* ── 저장 ── */
let DBP = null;
const db = () => DBP || (DBP = new Promise((ok, no) => { const r = indexedDB.open('qlear.rt', 1); r.onupgradeneeded = () => r.result.createObjectStore('recs', { keyPath: 'id' }); r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); }));
const tx = async (m, f) => { const d = await db(); return new Promise((ok, no) => { const t = d.transaction('recs', m), q = f(t.objectStore('recs')); t.oncomplete = () => ok(q && q.result); t.onerror = t.onabort = () => no(t.error); }); };
const put = async r => { RT.recs.set(r.id, r); await tx('readwrite', s => s.put(r)); };
RT.ready = tx('readonly', s => s.getAll()).then(L => { (L || []).forEach(r => RT.recs.set(r.id, r)); }).catch(e => console.warn('[retype] 저장소', e));

/* ── 문제 목록에 입히기: 다 된 문제는 그림을 바꿔 끼움 (원본은 it.img0) ── */
const wants = it => it && it.real && !it.pk && (it.img0 || it.img);
RT.apply = items => { RT.items = items; RT.stale.clear(); items.forEach(wear); if (RT.stale.size) recheck(); refont(); return items; };
function wear(it) { if (!wants(it)) return; if (it.img0) { it.img = it.img0; it.thk = it.thk0; } else { it.img0 = it.img; it.thk0 = it.thk; }
  const r = RT.recs.get(it.id); it.rt = r || null; if (!r) return;
  if (r.len !== it.img0.length) { RT.stale.add(it.id); return; }   /* 원본 그림이 바뀜(다시 자르기 등): 같은 그림인지 볼 때까지 원본을 보임 */
  if (r.st !== 'chk' && r.st !== 'org' && r.u) { it.img = r.u; it.thk = PT; } }

/* ── 그림 ── */
const loadImg = u => new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = () => no(new Error('그림을 열지 못했어요')); i.src = u; });
const cvs = (w, h) => { const c = document.createElement('canvas'); c.width = Math.max(1, Math.round(w)); c.height = Math.max(1, Math.round(h)); const g = c.getContext('2d'); g.fillStyle = '#fff'; g.fillRect(0, 0, c.width, c.height); return c; };
/* 원본이 정말 바뀌었는지: 가로세로 비율 + 24×24 밝기 */
function sig(im) { const c = cvs(24, 24); c.getContext('2d').drawImage(im, 0, 0, 24, 24); const d = c.getContext('2d').getImageData(0, 0, 24, 24).data, a = []; for (let i = 0; i < d.length; i += 4) a.push(d[i + 1] >> 3); return [+(im.naturalWidth / im.naturalHeight).toFixed(3), a]; }
const same = (a, b) => a && b && Math.abs(a[0] / b[0] - 1) < 0.04 && a[1].reduce((s, v, i) => s + Math.abs(v - b[1][i]), 0) / a[1].length < 1.2;

/* ── 우리 양식으로 그리기: 숨긴 틀에서 자리 잡기 → SVG → 캔버스 ── */
const CSS = `*{box-sizing:border-box}.rt{width:${W}px;font:400 ${FONT.fs * PT}px/1.75 "RT Serif";color:#111;background:#fff;word-break:keep-all;overflow-wrap:break-word;padding:14px 2px 8px}
.rt .katex{font-size:${FONT.ks}em;line-height:1.2}.rt p{margin:0}.rt .nw{white-space:nowrap}.rt .eq{margin:12px 0;padding-left:56px}.rt .r{text-align:right}
.rt .bx{border:4px solid #9aa3b5;border-radius:14px;padding:22px 34px;margin:24px 0}.rt .bg>b{display:block;text-align:center;font-weight:400;font-size:.86em;color:#555}.rt .bg p{margin:8px 0;padding-left:1.5em;text-indent:-1.5em}.rt .bg p *{text-indent:0}
.rt .fg{text-align:center;margin:26px 0}.rt .fg img{max-width:100%;vertical-align:middle}.rt .ch{display:grid;margin-top:22px;row-gap:8px;column-gap:16px}.rt .ch>div{white-space:nowrap}.rt .ch.c1>div{white-space:normal;padding-left:1.45em;text-indent:-1.45em}.rt .ch.c1>div *{text-indent:0}.rt .ch img{max-width:100%;vertical-align:top}`;
let KIT = null;
const dataUrl = async u => { const r = await fetch(u); if (!r.ok) throw new Error('글꼴을 받지 못했어요'); const b = await r.blob(); return new Promise((ok, no) => { const f = new FileReader(); f.onload = () => ok(String(f.result).replace(/^data:[^;]*/, 'data:font/woff2')); f.onerror = no; f.readAsDataURL(b); }); };
function kit() { return KIT || (KIT = (async () => {
  const [ko, la, kc] = await Promise.all([dataUrl(BASE + FONT.ko), dataUrl(BASE + FONT.la), fetch(KATEX + 'katex.min.css').then(r => r.text())]);
  let k = kc; const F = {}; for (const m of k.matchAll(/url\((fonts\/[^)]+\.woff2)\)/g)) F[m[1]] = ''; await Promise.all(Object.keys(F).map(async f => { F[f] = /Fraktur|Script|Typewriter|SansSerif/.test(f) ? '' : await dataUrl(KATEX + f); }));
  k = k.replace(/src:url\((fonts\/[^)]+\.woff2)\)[^;}]*/g, (_, f) => F[f] ? 'src:url(' + F[f] + ') format("woff2")' : 'src:local("x")');
  const css = `@font-face{font-family:"RT Serif";src:url(${ko}) format("woff2")}@font-face{font-family:"RT Serif";src:url(${la}) format("woff2");unicode-range:U+20-7E,U+A0-FF,U+2013-2014,U+2018-201A,U+201C-201E,U+2022,U+2026,U+2212}` + k + CSS;
  const fr = document.createElement('iframe'); fr.setAttribute('aria-hidden', 'true'); fr.tabIndex = -1; fr.style.cssText = 'position:fixed;left:-20000px;top:0;width:1200px;height:800px;border:0;visibility:hidden'; document.documentElement.append(fr);
  const d = fr.contentDocument; d.open(); d.write('<!doctype html><html><head><meta charset="utf-8"></head><body style="margin:0"></body></html>'); d.close(); const st = d.createElement('style'); st.textContent = css; d.head.append(st);
  return { d, css }; })().catch(e => { KIT = null; throw e; })); }
const esc = t => t.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const tex = t => window.katex.renderToString(t, { throwOnError: true, output: 'html', trust: false, strict: false });
/* 수식 뒤에 붙은 조사는 수식과 같은 줄에 */
const inl = s => String(s).split(/(\$[^$]+\$[^\s$]*)/).map(p => { const m = /^\$([^$]+)\$([^\s$]*)$/.exec(p); if (!m) { if (p.includes('$')) throw new Error('수식 기호 $의 짝이 맞지 않아요'); return esc(p); } const h = tex(m[1]) + esc(m[2]); return m[1].length < 34 ? '<span class="nw">' + h + '</span>' : h; }).join('');
const figTag = (n, figs, used) => { const f = figs[n - 1]; if (!f) throw new Error('[그림' + n + ']이 없어요'); if (!/^data:image\/(png|jpeg|webp);base64,[\w+/=]+$/.test(f.u)) throw new Error('[그림' + n + ']을 읽지 못했어요'); used.add(n); return `<img src="${f.u}" width="${Math.round(f.w * PT)}" height="${Math.round(f.h * PT)}">`; };
function html(rec) { const figs = rec.figs || [], used = new Set(); let out = '', box = ''; const F = s => s.split(/(\[그림\d+\])/).map(p => { const m = /^\[그림(\d+)\]$/.exec(p); return m ? figTag(+m[1], figs, used) : inl(p); }).join('');
  for (const l0 of String(rec.text || '').split('\n')) { const l = l0.trim(); if (!l) continue; let m;
    if (l === '[상자]' || l === '[보기]') { if (box) throw new Error('상자 안에 상자가 있어요'); box = l; out += l === '[상자]' ? '<div class="bx">' : '<div class="bx bg"><b>보기</b>'; }
    else if (l === '[/상자]' || l === '[/보기]') { if (box !== l.replace('/', '')) throw new Error(l + '의 짝이 없어요'); box = ''; out += '</div>'; }
    else if (/^(\[그림\d+\]\s*)+$/.test(l)) out += '<div class="fg">' + F(l) + '</div>';
    else if ((m = /^\$\$(.+)\$\$$/.exec(l))) out += '<div class="eq">' + tex(m[1]) + '</div>';
    else if ((m = /^\[오른쪽\]\s*(.+)$/.exec(l))) out += '<p class="r">' + F(m[1]) + '</p>';
    else out += '<p>' + F(l) + '</p>'; }
  if (box) throw new Error(box + '를 닫지 않았어요');
  const ch = (rec.ch || []).filter(x => String(x).trim()); if (ch.length) out += '<div class="ch">' + ch.map((c, i) => '<div>' + '①②③④⑤⑥⑦⑧⑨'[i] + ' ' + F(String(c)) + '</div>').join('') + '</div>';
  if (figs.length !== used.size) throw new Error('쓰지 않은 그림이 있어요'); return out; }
let CHAIN = Promise.resolve();
RT.draw = rec => { const p = CHAIN.then(() => draw(rec)); CHAIN = p.catch(() => {}); return p; };
async function draw(rec) { const { d, css } = await kit(), el = d.createElement('div'); el.className = 'rt'; el.innerHTML = html(rec); d.body.replaceChildren(el);
  await d.fonts.load(`${FONT.fs * PT}px "RT Serif"`, '가A'); await d.fonts.ready; await Promise.all([...el.querySelectorAll('img')].map(i => i.decode()));
  /* 보기: 한 줄에 다섯 → 셋 → 둘 → 하나씩, 들어가는 만큼 */
  const ch = el.querySelector('.ch'); if (ch) { const n = ch.children.length; for (const c of [n, 3, 2, 1]) { if (c > n) continue; ch.className = 'ch c' + c; ch.style.gridTemplateColumns = `repeat(${c},minmax(0,1fr))`; if (c === 1 || [...ch.children].every(x => x.scrollWidth <= x.clientWidth + 1)) break; } }
  /* 칸보다 긴 수식은 폭에 맞춰 줄임 (60%까지) */
  for (const k of el.querySelectorAll('.katex')) { const b = k.closest('.bx,.ch>div,p,.eq') || el, cs = d.defaultView.getComputedStyle(b), L = b.getBoundingClientRect().left + parseFloat(cs.paddingLeft), room = b.getBoundingClientRect().right - parseFloat(cs.paddingRight) - parseFloat(cs.borderRightWidth) - Math.max(L, 0), w = k.getBoundingClientRect().width; if (w > room && room > 0) { const r = room / w; if (r < 0.6) throw new Error('수식이 너무 길어요'); k.style.fontSize = (1.08 * r * 0.99).toFixed(3) + 'em'; } }
  const h = Math.ceil(el.getBoundingClientRect().height); if (el.scrollWidth > W + 6) throw new Error('칸보다 긴 줄이 있어요');
  const x = new XMLSerializer().serializeToString(el), svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${h}"><foreignObject x="0" y="0" width="${W}" height="${h}"><style xmlns="http://www.w3.org/1999/xhtml">${css.replace(/&/g, '&amp;').replace(/</g, '&lt;')}</style>${x}</foreignObject></svg>`;
  const im = await loadImg('data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg)); await im.decode(); const c = cvs(W, h); c.getContext('2d').drawImage(im, 0, 0); d.body.replaceChildren(); return c; }

/* 원본 그림이 바뀐 문제: 화질만 새로 그린 같은 문제면 그대로 쓰고, 다르면(다시 잘라 달라짐) 확인할 문제로 */
/* 예전 글꼴로 그려 둔 문제를 뒤에서 하나씩 다시 그림 */
const OLD_FAIL = new Set(); let REFONT = false;
async function refont() { if (REFONT) return; REFONT = true; let n = 0;
  try { for (const id of new Set(RT.items.filter(it => it.rt).map(it => it.id))) { const r0 = RT.recs.get(id); if (!r0 || !r0.u || r0.fv === FONT.v || OLD_FAIL.has(id)) continue;
    try { const u = (await RT.draw(r0)).toDataURL('image/png'), r = RT.recs.get(id); if (r !== r0 || r.fv === FONT.v) continue; r.u = u; r.fv = FONT.v; await put(r); byId(id).forEach(wear); n++; } catch (e) { OLD_FAIL.add(id); console.warn('[retype]', e); } } }
  finally { REFONT = false; } if (n && RT.on) RT.on(); }
let CHKING = false;
async function recheck() { if (CHKING) return; CHKING = true; let n = 0;
  try { for (const id of [...RT.stale]) { const it = byId(id)[0], r = RT.recs.get(id); RT.stale.delete(id); if (!it || !r) continue; const g = sig(await loadImg(it.img0)); if (!same(r.sig, g)) { r.st = 'chk'; r.why = '문제를 다시 잘라 원본 그림이 바뀌었어요'; } r.len = it.img0.length; r.sig = g; await put(r); byId(id).forEach(wear); n++; } }
  catch (e) { console.warn('[retype]', e); } finally { CHKING = false; } if (n && RT.on) RT.on(); }

/* ── 파일 넣기 ── books: 파일의 책과 짝지을 우리 책 이름(it.bn)을 고르는 함수. 하나로 정해지지 않으면 { ask: [책 이름들] }를 돌려줌 */
const qno = v => { const m = /(\d+)\D*$/.exec(String(v == null ? '' : v)); return m ? +m[1] : 0; };   /* '7쪽 01'이면 1 */
const CIRC = '①②③④⑤';
RT.load = async (J, bn, nameOf, step) => { if (!J || J.kind !== 'qlear-retype' || !Array.isArray(J.items)) throw new Error('다시 만든 문제 파일이 아니에요');
  if (!bn) { const all = [...new Set(RT.items.filter(wants).map(it => it.bn))], w = nameOf(J.book), hit = all.filter(b => nameOf(b) === w); if (hit.length !== 1) return { ask: hit.length ? hit : all }; bn = hit[0]; }
  const at = new Map(); RT.items.filter(it => wants(it) && it.bn === bn).forEach(it => { const k = it.pg + '|' + qno(it.no); at.set(k, (at.get(k) || []).concat([it])); });
  const R = { ok: 0, chk: 0, kept: 0, miss: [], bn }; let i = 0;
  for (const q of J.items) { if (step) step(++i, J.items.length); const ns = [].concat(q.n), L = ns.map(n => at.get(q.p + '|' + qno(n))).find(Boolean); if (!L) { R.miss.push(q.p + '쪽 ' + ns[0] + '번'); continue; }
    for (const it of L) { const old = RT.recs.get(it.id); if (old && old.by === 't') { R.kept++; continue; }   /* 선생님이 직접 고치거나 정한 문제는 덮어쓰지 않음 */
      const rec = { id: it.id, at: Date.now(), len: it.img0.length, sig: sig(await loadImg(it.img0)), st: 'ok', why: '', text: String(q.text || ''), ch: (q.ch || []).map(String), figs: q.figs || [], u: '', fv: FONT.v }, key = String(it.key || '').trim();
      if (L.length > 1) rec.why = '이 쪽에 같은 번호가 ' + L.length + '개 있어요'; else if (CIRC.includes(key[0] || ' ') && key.length === 1 && rec.ch.length <= CIRC.indexOf(key)) rec.why = '정답은 ' + key + '인데 보기가 ' + rec.ch.length + '개예요';
      try { rec.u = (await RT.draw(rec)).toDataURL('image/png'); } catch (e) { rec.why = e.message || String(e); }
      if (rec.why) rec.st = 'chk'; await put(rec); RT.stale.delete(it.id); wear(it); R[rec.st]++; } }
  return R; };
RT.stats = () => { const L = RT.items.filter(it => it.rt); return { ok: L.filter(it => it.rt.st === 'ok').length, chk: L.filter(it => it.rt.st === 'chk').length, org: L.filter(it => it.rt.st === 'org').length, all: L.length }; };

/* ── 선생님이 정하기 ── st: ok 다시 만든 것 · org 원본 그림 */
const byId = id => RT.items.filter(x => x.id === id);
RT.pick = async (id, st) => { const r = RT.recs.get(id); if (!r || (st === 'ok' && !r.u)) return; r.st = st; r.by = 't'; await put(r); byId(id).forEach(wear); };
RT.edit = async (id, text, ch) => { const r = Object.assign({}, RT.recs.get(id), { text, ch, fv: FONT.v }); r.u = (await RT.draw(r)).toDataURL('image/png'); r.st = 'ok'; r.by = 't'; r.why = ''; await put(r); byId(id).forEach(wear); };
window.RETYPE = RT;
})();
