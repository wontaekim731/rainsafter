/* QLEAR 학원 DB 접속 모듈 (학원용 문제 은행 1단계)
   문제 은행은 이 모듈의 connect()가 끝난 뒤에만 시작한다. 접속 전에는 접속 화면만 보인다.

   쓰는 법:
     QLEAR_ACADEMY.init({apiKey, projectId, bucket, getToken: async () => ({uid, tok, email})})
     const ac = await QLEAR_ACADEMY.connect('ABC123')   // 학원 코드로 접속 (처음이면 강사로 가입)
     QLEAR_ACADEMY.connected()                          // true일 때만 문제 은행을 연다
     await QLEAR_ACADEMY.resume()                       // 기억해 둔 학원으로 다시 접속 (실패하면 null)
     QLEAR_ACADEMY.onChange(fn)                         // 접속·끊김 때 fn(academy|null)

   lite.html과 같이 Firestore REST + Firebase 로그인 토큰을 쓴다 (SDK 없이). 저장 경로는 docs/academy-bank-step1.md */
(function () {
  'use strict';
  const KEY = 'qlear.academy';
  let cfg = null, cur = null;
  const subs = new Set();

  const enc = v => {
    if (v === null || v === undefined) return { nullValue: null };
    if (typeof v === 'boolean') return { booleanValue: v };
    if (typeof v === 'number') return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
    if (typeof v === 'string') return { stringValue: v };
    if (Array.isArray(v)) return { arrayValue: { values: v.map(enc) } };
    const fields = {};
    for (const k of Object.keys(v)) fields[k] = enc(v[k]);
    return { mapValue: { fields } };
  };
  const dec = x => {
    if (!x) return null;
    if ('stringValue' in x) return x.stringValue;
    if ('integerValue' in x) return Number(x.integerValue);
    if ('doubleValue' in x) return x.doubleValue;
    if ('booleanValue' in x) return x.booleanValue;
    if ('timestampValue' in x) return x.timestampValue;
    if ('arrayValue' in x) return (x.arrayValue.values || []).map(dec);
    if ('mapValue' in x) { const o = {}; const f = x.mapValue.fields || {}; for (const k in f) o[k] = dec(f[k]); return o; }
    return null;
  };
  const docOf = d => { const o = dec({ mapValue: { fields: d.fields || {} } }); o._id = d.name.split('/').pop(); return o; };

  const need = () => { if (!cfg) throw new Error('QLEAR_ACADEMY.init을 먼저 불러 주세요'); };
  const base = () => `https://firestore.googleapis.com/v1/projects/${cfg.projectId}/databases/(default)/documents`;
  async function req(method, path, body) {
    need();
    const a = await cfg.getToken();
    if (!a || !a.tok) throw new Error('로그인이 필요해요');
    const r = await fetch(base() + path, {
      method, headers: { 'content-type': 'application/json', authorization: 'Bearer ' + a.tok },
      body: body ? JSON.stringify(body) : undefined
    });
    if (r.status === 404) return null;
    const j = await r.json().catch(() => ({}));
    if (!r.ok) { const e = new Error((j.error && j.error.message) || ('요청 실패 ' + r.status)); e.status = r.status; throw e; }
    return j;
  }
  const get = async p => { const d = await req('GET', '/' + p); return d ? docOf(d) : null; };
  const set = (p, data) => req('PATCH', '/' + p, { fields: enc(data).mapValue.fields });
  const add = async (col, data) => { const d = await req('POST', '/' + col, { fields: enc(data).mapValue.fields }); return d.name.split('/').pop(); };

  const normCode = c => String(c || '').trim().toUpperCase().replace(/[^A-Z0-9]/g, '');
  const emit = () => subs.forEach(fn => { try { fn(cur); } catch (e) { console.error(e); } });
  const remember = ac => { try { ac ? localStorage.setItem(KEY, JSON.stringify({ aid: ac.aid, code: ac.code })) : localStorage.removeItem(KEY); } catch (e) {} };

  async function open(aid, code, uid) {
    const A = await get('academies/' + aid);
    if (!A) throw new Error('학원 정보를 읽을 수 없어요');
    const M = await get(`academies/${aid}/members/${uid}`);
    cur = { aid, code, name: A.name || '', brand: A.brand || {}, role: M ? M.role : null, uid };
    remember(cur); emit();
    return cur;
  }

  const api = {
    init(c) {
      if (!c || !c.projectId || typeof c.getToken !== 'function') throw new Error('projectId와 getToken이 필요해요');
      cfg = c;
    },
    /* 학원 코드로 접속. 구성원이 아니면 강사로 가입한 뒤 접속한다 */
    async connect(code) {
      need();
      const c = normCode(code);
      if (c.length < 4) throw new Error('학원 코드를 확인해 주세요');
      const C = await get('academyCodes/' + c);
      if (!C || !C.aid) throw new Error('없는 학원 코드예요');
      const a = await cfg.getToken();
      const M = await get(`academies/${C.aid}/members/${a.uid}`);
      if (!M) await set(`academies/${C.aid}/members/${a.uid}`, { role: 'teacher', email: a.email || '', code: c, at: Date.now() });
      return open(C.aid, c, a.uid);
    },
    /* 원장: 학원을 만들고 원장 구성원·학원 코드를 함께 만든다 */
    async create(name, code) {
      need();
      const a = await cfg.getToken();
      const c = normCode(code);
      if (c.length < 4) throw new Error('학원 코드는 4자 이상이에요');
      if (await get('academyCodes/' + c)) throw new Error('이미 쓰는 학원 코드예요');
      const aid = await add('academies', { name: String(name || '').trim(), ownerUid: a.uid, brand: {}, createdAt: Date.now() });
      await set(`academies/${aid}/members/${a.uid}`, { role: 'owner', email: a.email || '', code: c, at: Date.now() });
      await set('academyCodes/' + c, { aid });
      return open(aid, c, a.uid);
    },
    /* 기억해 둔 학원으로 다시 접속. 구성원에서 빠졌거나 실패하면 접속을 풀고 null */
    async resume() {
      let s = null;
      try { s = JSON.parse(localStorage.getItem(KEY) || 'null'); } catch (e) {}
      if (!s || !s.aid) return null;
      try {
        const a = await cfg.getToken();
        const ac = await open(s.aid, s.code, a.uid);
        if (!ac.role) throw new Error('구성원이 아니에요');
        return ac;
      } catch (e) { api.disconnect(); return null; }
    },
    disconnect() { cur = null; remember(null); emit(); },
    connected: () => !!(cur && cur.role),
    current: () => cur,
    onChange(fn) { subs.add(fn); return () => subs.delete(fn); },

    /* 공유 문제 은행: 접속해야만 쓸 수 있다 */
    async listItems() {
      if (!api.connected()) throw new Error('학원 DB에 먼저 접속해 주세요');
      const out = []; let page = '';
      do {
        const j = await req('GET', `/academies/${cur.aid}/items?pageSize=300${page ? '&pageToken=' + encodeURIComponent(page) : ''}`);
        (j && j.documents || []).forEach(d => out.push(docOf(d)));
        page = j && j.nextPageToken;
      } while (page);
      return out;
    },
    async addItem(item) {
      if (!api.connected()) throw new Error('학원 DB에 먼저 접속해 주세요');
      return add(`academies/${cur.aid}/items`, Object.assign({}, item, { createdBy: cur.uid, at: Date.now() }));
    },
    /* 문항 이미지 올리기: Storage academies/{aid}/items/{iid}.webp → 저장 경로를 돌려준다 */
    async uploadItemImage(iid, blob) {
      if (!api.connected()) throw new Error('학원 DB에 먼저 접속해 주세요');
      if (!cfg.bucket) throw new Error('Storage 버킷 이름(bucket)이 필요해요');
      const a = await cfg.getToken();
      const path = `academies/${cur.aid}/items/${iid}.webp`;
      const r = await fetch(`https://firebasestorage.googleapis.com/v0/b/${cfg.bucket}/o?uploadType=media&name=${encodeURIComponent(path)}`, {
        method: 'POST', headers: { 'content-type': blob.type || 'image/webp', authorization: 'Firebase ' + a.tok }, body: blob
      });
      if (!r.ok) throw new Error('이미지를 올리지 못했어요 (' + r.status + ')');
      return path;
    },
    _normCode: normCode
  };
  window.QLEAR_ACADEMY = api;
})();
