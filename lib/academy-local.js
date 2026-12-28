/* QLEAR 학원 로컬 문제 은행 (학원용 문제 은행 1단계)
   문제와 이미지는 서버에 올리지 않고 학원 안에 둔다.
   - 기기 저장(기본): 이 브라우저의 IndexedDB 'qlear.ab.<학원ID>'
   - 공유 폴더(선택): 원장 PC·NAS·동기화 폴더를 골라 연결. 같은 학원 선생님들이 같은 폴더를 연결해 함께 쓴다
     (PC의 크롬·엣지만 가능: File System Access API)
   공유 폴더 안 모양:
     qlear-bank/academy.json      {aid, name}  ← 다른 학원 폴더와 섞이지 않게 확인
     qlear-bank/items/<iid>.json  문항 하나 = 파일 하나 (여러 명이 동시에 넣어도 서로 덮어쓰지 않음)
     qlear-bank/images/<iid>.webp 문항 이미지

   쓰는 법 (학원 DB 접속 뒤에만):
     await QLEAR_LOCAL.open(QLEAR_ACADEMY.current())   // 이 학원 저장소 열기 (지난번 방식 기억)
     QLEAR_LOCAL.mode()                                // 'device' | 'folder' | 'folder-locked'(권한 다시 받아야 함)
     await QLEAR_LOCAL.linkFolder()                    // 버튼 클릭 안에서 불러야 함. 폴더 고르기 → 공유 폴더로 전환
     await QLEAR_LOCAL.unlock()                        // 'folder-locked'일 때 버튼 클릭 안에서
     await QLEAR_LOCAL.useDevice()                     // 다시 기기 저장으로
     const iid = await QLEAR_LOCAL.put(문항, 이미지Blob)
     await QLEAR_LOCAL.list() · get(iid) · image(iid) · remove(iid)
     await QLEAR_LOCAL.copyDeviceToFolder()            // 기기에 모아 둔 문항을 공유 폴더로 옮겨 담기
   문항 모양은 docs/academy-bank-step1.md */
(function () {
  'use strict';
  const META = 'qlear.ab.meta';            // 학원별 저장 방식·폴더 핸들 기억
  let ac = null, db = null, dir = null, locked = false, handle = null;

  const idb = (name, stores) => new Promise((ok, no) => {
    const r = indexedDB.open(name, 1);
    r.onupgradeneeded = () => stores.forEach(s => { if (!r.result.objectStoreNames.contains(s)) r.result.createObjectStore(s); });
    r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error);
  });
  const tx = (d, store, mode, fn) => new Promise((ok, no) => {
    const t = d.transaction(store, mode), s = t.objectStore(store); let out;
    Promise.resolve(fn(s)).then(v => { out = v; });
    t.oncomplete = () => ok(out); t.onerror = () => no(t.error);
  });
  const req = r => new Promise((ok, no) => { r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
  let metaDb = null;
  const meta = async () => metaDb || (metaDb = await idb(META, ['m']));
  const metaGet = async k => { const d = await meta(); return tx(d, 'm', 'readonly', s => req(s.get(k))); };
  const metaSet = async (k, v) => { const d = await meta(); return tx(d, 'm', 'readwrite', s => { v == null ? s.delete(k) : s.put(v, k); }); };

  const gate = () => {
    const A = window.QLEAR_ACADEMY;
    if (A && !A.connected()) throw new Error('학원 DB에 먼저 접속해 주세요');
    if (!ac) throw new Error('QLEAR_LOCAL.open을 먼저 불러 주세요');
  };
  const newId = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
  const safe = id => { if (!/^[a-z0-9_-]{4,40}$/i.test(String(id))) throw new Error('문항 ID가 이상해요'); return id; };

  /* ── 공유 폴더 ── */
  async function bankDir(root, make) {
    const b = await root.getDirectoryHandle('qlear-bank', { create: make });
    const sub = { items: await b.getDirectoryHandle('items', { create: true }), images: await b.getDirectoryHandle('images', { create: true }) };
    return { root: b, ...sub };
  }
  async function readJson(d, name) {
    try { const f = await (await d.getFileHandle(name)).getFile(); return JSON.parse(await f.text()); }
    catch (e) { if (e && (e.name === 'NotFoundError' || e.name === 'TypeMismatchError')) return null; throw e; }
  }
  async function writeFile(d, name, data) {
    const w = await (await d.getFileHandle(name, { create: true })).createWritable();
    await w.write(data); await w.close();
  }
  async function attach(root) {
    const b = await bankDir(root, true);
    const m = await readJson(b.root, 'academy.json');
    if (m && m.aid && m.aid !== ac.aid) throw new Error(`이 폴더는 다른 학원(${m.name || m.aid}) 문제 은행이에요`);
    if (!m) await writeFile(b.root, 'academy.json', JSON.stringify({ aid: ac.aid, name: ac.name || '', created: Date.now() }));
    dir = b; locked = false; handle = root;
  }
  const perm = async (h, ask) => {
    if (!h.queryPermission) return 'granted';
    const o = { mode: 'readwrite' };
    let p = await h.queryPermission(o);
    if (p !== 'granted' && ask) p = await h.requestPermission(o);
    return p;
  };

  /* ── 저장소 하나로 감싸기 ── */
  const store = {
    async put(it, img) {
      if (dir) { await writeFile(dir.items, it.id + '.json', JSON.stringify(it)); if (img) await writeFile(dir.images, it.id + '.webp', img); return; }
      await tx(db, 'items', 'readwrite', s => { s.put(it, it.id); });
      if (img) await tx(db, 'images', 'readwrite', s => { s.put(img, it.id); });
    },
    async get(id) {
      if (dir) return readJson(dir.items, id + '.json');
      return (await tx(db, 'items', 'readonly', s => req(s.get(id)))) || null;
    },
    async image(id) {
      if (dir) { try { return await (await dir.images.getFileHandle(id + '.webp')).getFile(); } catch (e) { return null; } }
      return (await tx(db, 'images', 'readonly', s => req(s.get(id)))) || null;
    },
    async list() {
      if (dir) {
        const out = [];
        for await (const [name, h] of dir.items.entries()) {
          if (h.kind !== 'file' || !name.endsWith('.json')) continue;
          try { out.push(JSON.parse(await (await h.getFile()).text())); } catch (e) { console.warn('[QLEAR_LOCAL] 읽지 못한 문항', name); }
        }
        return out;
      }
      return (await tx(db, 'items', 'readonly', s => req(s.getAll()))) || [];
    },
    async remove(id) {
      if (dir) { for (const [d, n] of [[dir.items, id + '.json'], [dir.images, id + '.webp']]) { try { await d.removeEntry(n); } catch (e) {} } return; }
      await tx(db, 'items', 'readwrite', s => { s.delete(id); });
      await tx(db, 'images', 'readwrite', s => { s.delete(id); });
    }
  };

  const api = {
    canLinkFolder: () => typeof window.showDirectoryPicker === 'function',
    async open(academy) {
      if (!academy || !academy.aid) throw new Error('학원 DB에 먼저 접속해 주세요');
      ac = academy; dir = null; locked = false; handle = null;
      db = await idb('qlear.ab.' + ac.aid, ['items', 'images']);
      const m = await metaGet(ac.aid);
      if (m && m.mode === 'folder' && m.handle) {
        handle = m.handle;
        if ((await perm(m.handle, false)) === 'granted') { try { await attach(m.handle); } catch (e) { locked = true; } }
        else locked = true;
      }
      return api.mode();
    },
    mode: () => (dir ? 'folder' : locked ? 'folder-locked' : 'device'),
    folderName: () => (handle && handle.name) || null,
    async linkFolder() {
      gate();
      if (!api.canLinkFolder()) throw new Error('공유 폴더 연결은 PC의 크롬·엣지에서만 돼요');
      const h = await window.showDirectoryPicker({ id: 'qlear-bank', mode: 'readwrite' });
      if ((await perm(h, true)) !== 'granted') throw new Error('폴더 쓰기 권한이 필요해요');
      await attach(h);
      await metaSet(ac.aid, { mode: 'folder', handle: h });
      return api.mode();
    },
    async unlock() {
      gate();
      if (!handle) return api.mode();
      if ((await perm(handle, true)) !== 'granted') throw new Error('폴더 쓰기 권한이 필요해요');
      await attach(handle);
      return api.mode();
    },
    async useDevice() { gate(); dir = null; locked = false; handle = null; await metaSet(ac.aid, { mode: 'device' }); return api.mode(); },

    async put(item, img) {
      gate();
      if (locked) throw new Error('공유 폴더 권한을 다시 받아 주세요 (unlock)');
      const A = window.QLEAR_ACADEMY, me = A && A.current && A.current();
      const it = Object.assign({}, item);
      it.id = safe(it.id || newId());
      if (!it.createdBy && me) it.createdBy = me.uid;
      if (!it.at) it.at = Date.now();
      it.aid = ac.aid;
      await store.put(it, img || null);
      return it.id;
    },
    async get(id) { gate(); return store.get(safe(id)); },
    async image(id) { gate(); return store.image(safe(id)); },
    async list() { gate(); if (locked) throw new Error('공유 폴더 권한을 다시 받아 주세요 (unlock)'); return store.list(); },
    async remove(id) { gate(); return store.remove(safe(id)); },
    /* 기기에 모아 둔 문항을 공유 폴더로 옮겨 담기 (기기 쪽은 지우지 않음) → 담은 개수 */
    async copyDeviceToFolder() {
      gate();
      if (!dir) throw new Error('공유 폴더를 먼저 연결해 주세요');
      const items = (await tx(db, 'items', 'readonly', s => req(s.getAll()))) || [];
      let n = 0;
      for (const it of items) {
        if (await readJson(dir.items, it.id + '.json')) continue;
        const img = await tx(db, 'images', 'readonly', s => req(s.get(it.id)));
        await store.put(it, img || null); n++;
      }
      return n;
    }
  };
  window.QLEAR_LOCAL = api;
})();
