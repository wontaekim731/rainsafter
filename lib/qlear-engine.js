/* QLEAR 문제 분류 엔진 (공유용) — 문제 사진 한 장 → 유형(129개) 순위
   다른 페이지·프로젝트에서 이 한 줄로 불러 씀:
     <script src="https://wontaekim731.github.io/rainsafter/lib/qlear-engine.js"></script>
   쓰는 법:
     const r = await QLEAR_ENGINE.classify(이미지);            // 과목 자동
     const r = await QLEAR_ENGINE.classify(이미지,{subject:'PS'}); // 과목을 알면 주기 (더 정확)
     r.top → [{code:'PSQ05', name:'중복조합과 정수해', subject:'PS', p:0.41}, ...]
   이미지: canvas · <img> · ImageBitmap · Blob/File · 그림 주소(문자열)
   과목 코드: C1 공통수학1 · C2 공통수학2 · M1 수학Ⅰ · M2 수학Ⅱ · PS 확률과 통계
   옵션 profile: 우리 학원 유형 체계(아래 '우리 학원 유형 체계' 설명). 없으면 엔진 유형 그대로
   옵션 math: 수식 읽기(기본: 과목 자동일 때만 켬. 과목을 주면 꺼도 정확도 거의 같고 약 3배 빠름 — 158문제 측정 2026-12)
   처음 쓸 때 받는 양: 글자 읽기 약 30MB, 수식 읽기 약 130MB (이후 브라우저 캐시). 전부 기기 안에서 계산, 서버로 보내는 것 없음.
   엔진 본체는 fillin.html(테스트 주소)의 ENG와 같은 계산: engine-v5(PaddleOCR 글로 학습) + 유형 규칙. 고친 기록(기기별 학습)은 넣지 않음. */
(function(){
if(window.QLEAR_ENGINE)return;
const VER='2026.12.07';
const ROOT=(()=>{try{const s=document.currentScript&&document.currentScript.src;if(s)return new URL('../',s).href}catch(e){}return new URL('./',location.href).href})();   /* .../rainsafter/ */
const LIB=ROOT+'lib/';
const NAMES={"C1Q01":"다항식의 연산","C1Q02":"곱셈 공식의 변형","C1Q03":"다항식의 나눗셈·연산 활용","C1Q04":"항등식과 미정계수","C1Q05":"나머지정리·인수 정리","C1Q06":"인수분해","C1Q07":"인수분해의 활용","C1Q08":"복소수의 연산","C1Q09":"복소수의 거듭제곱","C1Q10":"이차방정식의 풀이와 판별식","C1Q11":"근과 계수의 관계","C1Q12":"이차방정식과 이차함수","C1Q13":"이차함수와 직선","C1Q14":"이차함수의 최대·최소","C1Q15":"삼차·사차방정식","C1Q16":"x³=±1의 허근 ω","C1Q17":"연립이차·부정방정식과 활용","C1Q18":"일차부등식·절댓값 부등식","C1Q19":"이차부등식","C1Q20":"연립이차부등식과 활용","C1Q21":"경우의 수","C1Q22":"순열","C1Q23":"조합","C1Q24":"행렬의 뜻과 덧셈","C1Q25":"행렬의 곱셈과 성질","C1Q26":"행렬의 활용","C2Q01":"두 점 사이의 거리","C2Q02":"선분의 내분","C2Q03":"직선의 방정식","C2Q04":"직선의 수직과 평행","C2Q05":"점과 직선 사이의 거리","C2Q06":"원의 방정식","C2Q07":"원과 직선·원의 접선","C2Q08":"평행이동","C2Q09":"대칭이동","C2Q10":"대칭이동과 최단 거리","C2Q11":"집합과 포함 관계","C2Q12":"집합의 연산","C2Q13":"원소의 개수","C2Q14":"부분집합의 개수","C2Q15":"명제와 조건","C2Q16":"역·대우와 필요충분조건","C2Q17":"절대부등식","C2Q18":"함수의 뜻과 일대일대응","C2Q19":"합성함수","C2Q20":"역함수","C2Q21":"함수의 개수","C2Q22":"유리식·유리함수","C2Q23":"무리식·무리함수","M2L0":"기본 극한 연산","M2L1":"그래프로 주어진 함수","M2L2":"식으로 주어진 함수","M2L3":"다항함수","M2L4":"연속인 함수","M2L5":"도형에서 정의된 함수","M2Q10":"미분계수의 정의","M2Q11":"도함수 계산","M2Q12":"미분가능성","M2Q13":"접선의 방정식","M2Q14":"롤의 정리와 평균값 정리","M2Q15":"증가·감소와 극값","M2Q16":"조건으로 함수 추론","M2Q17":"최대·최소","M2Q18":"실근의 개수와 교점","M2Q19":"부등식이 항상 성립할 조건","M2Q20":"수직선 위의 운동","M2Q21":"부정적분","M2Q22":"정적분 계산","M2Q23":"정적분으로 정의된 함수","M2Q24":"주기·대칭 함수의 정적분과 추론","M2Q25":"넓이","PSQ01":"원순열","PSQ02":"중복순열·같은 것이 있는 순열","PSQ03":"최단 경로","PSQ04":"분할과 분배","PSQ05":"중복조합과 정수해","PSQ06":"함수의 개수","PSQ07":"빈칸 추론","PSQ08":"이항정리","PSQ09":"수학적 확률","PSQ10":"덧셈정리와 여사건","PSQ11":"조건부확률","PSQ12":"사건의 독립","PSQ13":"독립시행","PSQ14":"이산확률변수의 평균·분산","PSQ15":"이항분포","PSQ16":"연속확률변수와 확률밀도함수","PSQ17":"정규분포와 표준화","PSQ18":"통계적 추정","Q01":"거듭제곱근의 뜻과 계산","Q02":"자연수·유리수가 되는 조건","Q03":"지수법칙 계산","Q04":"지수 조건식 변형","Q05":"지수·로그 실생활 공식","Q06":"로그의 정의와 조건","Q07":"로그 계산","Q08":"로그 성질의 활용","Q09":"로그 추론·빈칸·진위","Q10":"상용로그","Q11":"지수·로그함수 그래프 기본","Q12":"지수·로그함수 최대·최소","Q13":"지수·로그 대소 비교","Q14":"두 곡선의 교점","Q15":"지수·로그 그래프와 직선","Q16":"역함수와 두 그래프의 관계","Q17":"그래프와 도형","Q18":"지수방정식·부등식","Q19":"로그방정식·부등식","Q20":"지수·로그 고난도","Q21":"일반각·호도법·부채꼴","Q22":"삼각함수의 정의와 관계식","Q23":"삼각함수의 성질","Q24":"삼각함수의 그래프","Q25":"삼각함수 최대·최소","Q26":"삼각방정식·부등식","Q27":"사인법칙","Q28":"코사인법칙","Q29":"삼각형·사각형의 넓이","Q30":"등차수열","Q31":"등차수열의 합","Q32":"등비수열","Q33":"등비수열의 합","Q34":"Sₙ과 aₙ의 관계","Q35":"수열의 규칙·추론","Q36":"Σ의 성질과 계산","Q37":"Σ의 활용","Q38":"빈칸 추론","Q39":"수열의 귀납적 정의","Q40":"수학적 귀납법"};
const SUBJECTS={C1:'공통수학1',C2:'공통수학2',M1:'수학Ⅰ',M2:'수학Ⅱ',PS:'확률과 통계'};
const subj=id=>id.startsWith('M2')?'M2':id.startsWith('PS')?'PS':id.startsWith('C1')?'C1':id.startsWith('C2')?'C2':'M1';

/* ── 불러오기 ── */
const addScript=src=>new Promise((ok,no)=>{const s=document.createElement('script');s.src=src;s.charset='utf-8';s.onload=()=>ok();s.onerror=()=>no(new Error('불러오기 실패: '+src));document.head.appendChild(s)});
let pModel=null,pOcr=null,pMath=null;
const model=()=>pModel||(pModel=fetch(LIB+'engine-v5.json').then(r=>{if(!r.ok)throw new Error('engine '+r.status);return r.json()}).then(M=>{M.ix=new Map(M.f.map((k,i)=>[k,i]));return M}).catch(e=>{pModel=null;throw e}));
/* 다른 주소(교차 출처)에서 부르면 ort 일꾼(proxy)을 만들 수 없어 끔 */
const sameOrigin=(()=>{try{return new URL(ROOT).origin===location.origin}catch(e){return false}})();
const ocrLib=()=>pOcr||(pOcr=(async()=>{if(!window.POCR){if(window.POCR_BASE==null)window.POCR_BASE=LIB+'pocr/';if(!sameOrigin&&window.POCR_PROXY==null)window.POCR_PROXY=false;await addScript(LIB+'pocr/pocr.js')}await POCR.load()})().catch(e=>{pOcr=null;throw e}));
const mathLib=()=>pMath||(pMath=(async()=>{await ocrLib();if(!window.MOCR){if(window.MOCR_BASE==null)window.MOCR_BASE=LIB+'mocr/';await addScript(LIB+'mocr/mocr.js')}await MOCR.load()})().catch(e=>{pMath=null;throw e}));

/* ── 그림 → 흰 바탕 canvas (긴 쪽 최대 1600) ── */
async function toCanvas(src){let img=src;
  if(typeof src==='string'){img=await new Promise((ok,no)=>{const i=new Image();i.crossOrigin='anonymous';i.onload=()=>ok(i);i.onerror=()=>no(new Error('그림을 열 수 없음'));i.src=src})}
  else if(src instanceof Blob){img=await createImageBitmap(src)}
  const W=img.naturalWidth||img.videoWidth||img.width,H=img.naturalHeight||img.videoHeight||img.height;if(!W||!H)throw new Error('빈 그림');
  const r=Math.min(1,1600/Math.max(W,H)),c=document.createElement('canvas');c.width=Math.round(W*r);c.height=Math.round(H*r);
  const g=c.getContext('2d');g.fillStyle='#fff';g.fillRect(0,0,c.width,c.height);g.drawImage(img,0,0,c.width,c.height);try{img.close&&img.close()}catch(e){}return c}

/* ── 엔진 계산 (fillin.html ENG와 같음) ── */
const norm=t=>String(t||'').replace(/\n/g,' ').replace(/[^가-힣a-zA-Z0-9()=<>+\-.,\[\] ]/g,' ').replace(/\s+/g,' ').trim();
function vec(M,t,mt){t=String(t||'').replace(/\d{5}\s*[-—–]\s*\d{4}/g,' ');const g=new Map();
  for(let w of norm(t).toLowerCase().split(' ')){if(!w)continue;w=' '+w+' ';for(const n of [2,3,4]){if(w.length<n)continue;for(let i=0;i+n<=w.length;i++){const k=w.slice(i,i+n);if(M.ix.has(k))g.set(k,(g.get(k)||0)+1)}}}
  const v={};let s2=0;for(const [k,c] of g){const x=(1+Math.log(c))*M.idf[M.ix.get(k)];v[k]=x;s2+=x*x}const n=Math.sqrt(s2)||1;for(const k in v)v[k]=v[k]/n;
  if(M.math&&mt){const T=String(mt).split(' ').filter(Boolean),h=new Map();for(const n of [1,2,3])for(let i=0;i+n<=T.length;i++){const k='§'+T.slice(i,i+n).join(' ');if(M.ix.has(k))h.set(k,(h.get(k)||0)+1)}
    const u={};let q2=0;for(const [k,c] of h){const x=(1+Math.log(c))*M.idf[M.ix.get(k)];u[k]=x;q2+=x*x}const m=Math.sqrt(q2)||1;for(const k in u)v[k]=u[k]/m}
  return v}
function rules(M,p,t,mt){const T=String(t||'').replace(/\s+/g,''),X=String(mt||''),f=new Array(M.cls.length).fill(1),set=(id,x)=>{const i=M.cls.indexOf(id);if(i>=0)f[i]*=x};
  if(!/Σ|∑|시그마|수열의합|합을|합이|합은|합의|S_?n|Sₙ/.test(T)&&!/\\sum|\\Sigma|\( ?[0-9]* ?[a-z] _ k\b|_ 1 \+ \S+ _ 2 \+|\\cdots \+|\+ \\cdots/.test(X)&&!/\+[~.·…]{1,4}\+|…\+|\+…/.test(T)){set('Q36',0.15);set('Q37',0.15)}
  if(/대소|[A-Ca-c]<[A-Ca-c]<[A-Ca-c]|[A-Ca-c]>[A-Ca-c]>[A-Ca-c]/.test(T)||/[A-C] < [A-C] < [A-C]/.test(X))set('Q13',5);
  if(/증가|감소/.test(T)&&/지수함수|로그함수|밑/.test(T)&&!/미분|도함수|극값/.test(T))set('Q11',3);
  if(/다항함수/.test(T)&&(/\\lim|l i m/.test(X)||/lim/.test(T))&&/(^| )f \(/.test(X)){set('M2L3',3)}
  if(/미분가능|미분 가능/.test(String(t||'')))set('M2Q12',4);
  {const hiPow=/l i m|\\lim/.test(X)&&/\^ ?[5-9]\b|\^ ?n\b|\^ ?\{? ?[1-9][0-9]/.test(X),fd=/f ?\( ?[a-z0-9]+ ?\+ ?h ?\) ?- ?f|f ?\( ?x ?\) ?- ?f ?\( ?-? ?[0-9a-z] ?\)/.test(X);
   if(hiPow||fd)set('M2Q10',3);
   else if(!/미분|도함수|접선|극값|극대|극소|증가|감소|평균값|롤의|속도|가속도|최[댓대숫솟소]|최대|최소|변곡|구간|기울기|변화율/.test(T)&&!/\\prime|f '|f ' /.test(X))for(const c of M.cls)if(/^M2Q1\d$|^M2Q20$/.test(c))set(c,0.5)}
  const q=p.map((x,i)=>x*f[i]),s=q.reduce((a,b)=>a+b,0)||1;return q.map(x=>x/s)}
/* 전체 129유형 확률 (sj가 있으면 그 과목 안에서만) */
function probs(M,v,t,mt,sj){const z=M.b.slice();for(const k in v){const i=M.ix.get(k);for(const [c,w] of M.w[i])z[c]+=v[k]*w}
  const mx=Math.max(...z);let p=z.map((x,c)=>(!sj||subj(M.cls[c])===sj)?Math.exp(x-mx):0);const s=p.reduce((a,b)=>a+b,0)||1;p=p.map(x=>x/s);return rules(M,p,t,mt)}

/* ── 공개 함수 ── */
async function read(src,o){o=o||{};const c=src&&src.getContext&&!o.copy?src:await toCanvas(src);await ocrLib();
  const r=await POCR.read(c);let mt='';
  if(o.math){try{await mathLib();mt=MOCR.tok(await MOCR.read(c,r.words))}catch(e){console.warn('[QLEAR_ENGINE] 수식 읽기 실패',e)}}
  return {text:r.text||'',mathText:mt}}
function rankText(M,text,mathText,subject,topN){
  const v=vec(M,text,mathText);if(!Object.keys(v).length)return {subject:null,subjectP:0,top:[],bySubject:{}};
  const full=probs(M,v,text,mathText,null),sum={};M.cls.forEach((c,i)=>{const k=subj(c);sum[k]=(sum[k]||0)+full[i]});
  let sj=subject&&subject!=='auto'?subject:Object.entries(sum).sort((a,b)=>b[1]-a[1])[0][0];
  const p=probs(M,v,text,mathText,sj),top=p.map((x,i)=>({code:M.cls[i],name:NAMES[M.cls[i]]||M.cls[i],subject:subj(M.cls[i]),p:+x.toFixed(4)})).filter(x=>x.p>0).sort((a,b)=>b.p-a.p).slice(0,topN||5);
  const bySubject={};for(const k in sum)bySubject[k]=+sum[k].toFixed(4);
  return {subject:sj,subjectP:subject&&subject!=='auto'?null:+sum[sj].toFixed(4),top,bySubject}}
/* ── 우리 학원 유형 체계 (선택) ──
   엔진은 그대로 두고, 결과 위에 학원·선생님 기준을 덮어씀. profile 옵션이 없으면 지금과 똑같이 동작.
   profile = {
     id, name, prefix:'SB', color:'#0F766E',
     types:[{id:'SB-07', name:'경우의 수 세기', from:['PSQ05','PSQ06']}], // 이름 바꾸기(코드 1개) · 합치기(여러 개)
     split:[{from:'PSQ05', id:'SB-08', name:'정수해 세기', when:['정수해','음이 아닌 정수'], // 글에 낱말이 있으면 나누기
             examples:[{text:'…', to:'new'|'old'}]}],  // 선생님이 예시에 답한 것: 비슷한 글끼리 투표 (learnSplit으로 when도 뽑음)
     hide:['C1Q01'],                        // 우리 학원은 안 쓰는 유형
     corrections:[{text:'문제 글', to:'SB-08'}] // 선생님 교정: 비슷한 글이 오면 그 유형을 맨 위로
     strict:false,                           // true면 체계에 없는 엔진 유형은 결과에서 뺌
     confirmBelow:0.75                       // 나누기 확신이 이보다 낮으면 결과에 confirm:true ("확인" 표시)
   }
   학원 기본 + 선생님 조정: QLEAR_ENGINE.mergeProfiles(학원, 선생님) → 선생님 쪽이 이김 */
function grams(s){s=String(s||'').replace(/\\(left|right|displaystyle|mathrm|dfrac|frac|,|;| )/g,'').replace(/[{}$\\]/g,'').replace(/\s+/g,'');const g=new Set();for(let i=0;i+3<=s.length;i++)g.add(s.slice(i,i+3));return g}
function simText(a,b){const A=grams(a),B=grams(b);if(!A.size||!B.size)return 0;let n=0;A.forEach(x=>{if(B.has(x))n++});return n/(A.size+B.size-n)}
/* 예시 문제로 나누기 배우기: 선생님이 "그대로 / 새 유형으로" 답한 예시 → 나누는 낱말(when) + 비슷한 글 투표
   split.examples = [{text, to:'new'|'old'}]  (to 'new' = 새 유형 split.id, 'old' = 원래 유형 split.from) */
function toks(s){const out=new Set();String(s||'').split(/[^가-힣A-Za-z0-9]+/).forEach(w=>{if(w.length<2)return;out.add(w);
  if(/^[가-힣]+$/.test(w))for(let n=2;n<w.length;n++)out.add(w.slice(0,n))});return out}
function learnSplit(ex,o){o=o||{};ex=(ex||[]).filter(e=>e&&e.text&&(e.to==='new'||e.to==='old'));
  const N=ex.filter(e=>e.to==='new').map(e=>toks(e.text)),O=ex.filter(e=>e.to==='old').map(e=>toks(e.text));
  if(!N.length)return {when:[],nNew:0,nOld:O.length};
  const cnt=(L,t)=>L.reduce((s,S)=>s+(S.has(t)?1:0),0),cand=new Set();N.forEach(S=>S.forEach(t=>cand.add(t)));
  const sc=[];cand.forEach(t=>{const pn=cnt(N,t)/N.length,po=O.length?cnt(O,t)/O.length:0;if(pn>=(o.minNew||0.6)&&po<=(o.maxOld||0.2))sc.push({t,s:pn-po,pn,po})});
  sc.sort((a,b)=>b.s-a.s||b.t.length-a.t.length);
  const when=[];for(const x of sc){if(when.some(w=>w.indexOf(x.t)>=0||x.t.indexOf(w)>=0))continue;when.push(x.t);if(when.length>=(o.max||3))break}
  return {when,nNew:N.length,nOld:O.length}}
/* 한 문제를 나눌지 정하기 → {toNew, conf(0.5~1)} : 예시가 있으면 비슷한 글 3개 투표, 낱말이 맞으면 보탬 */
function splitDecide(sp,text){const ex=(sp.examples||[]).filter(e=>e&&e.text);let pNew=0.5,best=0;
  if(ex.length){const sims=ex.map(e=>({s:simText(text,e.text),n:e.to==='new'})).sort((a,b)=>b.s-a.s).slice(0,3);best=sims[0].s;
    if(best>=0.85)return {toNew:sims[0].n,conf:0.99};   /* 선생님이 직접 답한 문제(거의 같은 글)는 그 답 그대로 */
    const tot=sims.reduce((a,b)=>a+b.s,0);if(tot>0)pNew=sims.reduce((a,b)=>a+(b.n?b.s:0),0)/tot;}
  const hit=(sp.when||[]).some(w=>w&&text.indexOf(w)>=0);
  if((sp.when||[]).length){const w=ex.length?Math.min(0.7,Math.max(0.3,best*1.5)):0;pNew=pNew*w+(hit?0.92:0.08)*(1-w)}
  return {toNew:pNew>0.5,conf:+Math.max(pNew,1-pNew).toFixed(3)}}
/* 다음에 물어볼 예시 고르기: 이미 답한 건 빼고, 예시가 없으면 서로 다른 글 위주, 있으면 가장 헷갈리는 것부터 */
function pickExamples(pool,sp,k){k=k||5;const done=new Set((sp.examples||[]).map(e=>e.text));
  const left=(pool||[]).filter(p=>p&&p.text&&!done.has(p.text));
  if(!(sp.examples||[]).length&&!(sp.when||[]).length){const out=[];
    while(out.length<k&&left.length){let bi=0,bs=-1;left.forEach((p,i)=>{const d=out.length?Math.min(...out.map(q=>1-simText(p.text,q.text))):(p.text.length%97)/97;if(d>bs){bs=d;bi=i}});out.push(left.splice(bi,1)[0])}
    return out}
  return left.map(p=>Object.assign({},p,{_d:splitDecide(sp,p.text)})).sort((a,b)=>a._d.conf-b._d.conf).slice(0,k)}
function mergeProfiles(base,over){base=base||{};over=over||{};
  const claimed=new Set();(over.types||[]).forEach(t=>(t.from||[]).forEach(c=>claimed.add(c)));
  const oid=new Set((over.types||[]).map(t=>t.id));
  const types=(base.types||[]).filter(t=>!oid.has(t.id)).map(t=>Object.assign({},t,{from:(t.from||[]).filter(c=>!claimed.has(c))})).filter(t=>t.from.length||!(base.types||[]).find(b=>b.id===t.id&&(b.from||[]).length));
  return {id:over.id||base.id,name:over.name||base.name,prefix:over.prefix||base.prefix,color:over.color||base.color,
    types:(over.types||[]).concat(types),split:(over.split||[]).concat(base.split||[]),
    hide:Array.from(new Set((base.hide||[]).concat(over.hide||[]))),corrections:(over.corrections||[]).concat(base.corrections||[]),
    strict:over.strict!=null?!!over.strict:!!base.strict,layers:[base.id||'academy',over.id||'teacher']}}
function applyProfile(r,P,topN){if(!P)return r;topN=topN||5;const text=(r.text||'')+' '+(r.mathText||'');
  const hide=new Set(P.hide||[]),map={},info={};
  (P.types||[]).forEach(t=>{info[t.id]={id:t.id,name:t.name||t.id,color:t.color||P.color||null};(t.from||[]).forEach(c=>{map[c]=t.id})});
  const sp={},spConf={};(P.split||[]).forEach(s=>{if(s.id&&!info[s.id])info[s.id]={id:s.id,name:s.name||s.id,color:s.color||P.color||null};
    if(sp[s.from]||spConf[s.from])return;if(!(s.when||[]).length&&!(s.examples||[]).length)return;
    const d=splitDecide(s,text);if(d.toNew)sp[s.from]=s.id;spConf[s.from]={conf:d.conf,id:s.id}});
  const agg={};
  (r.top||[]).forEach(x=>{if(hide.has(x.code))return;const id=sp[x.code]||map[x.code]||(P.strict?null:x.code);if(!id)return;
    const a=agg[id]||(agg[id]=Object.assign({code:id,p:0,engine:[],subject:x.subject},info[id]||{name:x.name,color:null}));a.p+=x.p;a.engine.push(x.code);
    if(spConf[x.code]){a.splitConf=spConf[x.code].conf;if(spConf[x.code].conf<(P.confirmBelow||0.75))a.confirm=true}});
  let best=null;(P.corrections||[]).forEach(c=>{const s=simText(r.text,c.text);if(s>=0.6&&(!best||s>best.s))best={s,to:c.to}});
  if(best){const a=agg[best.to]||(agg[best.to]=Object.assign({code:best.to,p:0,engine:[],subject:r.subject},info[best.to]||{name:best.to,color:null}));
    const mx=Math.max(0,...Object.values(agg).map(v=>v.p));a.p=Math.max(a.p,mx)+0.01;a.corrected=+best.s.toFixed(2)}
  const tot=Object.values(agg).reduce((s,v)=>s+v.p,0)||1;
  const top=Object.values(agg).map(v=>Object.assign(v,{p:+(v.p/tot).toFixed(4)})).sort((a,b)=>b.p-a.p).slice(0,topN);
  return Object.assign({},r,{top,confirm:!!(top[0]&&top[0].confirm),engineTop:(r.top||[]).slice(0,topN),profile:{id:P.id||null,name:P.name||null,prefix:P.prefix||null,layers:P.layers||[P.id||'profile']}})}
async function classify(src,o){o=Object.assign({subject:'auto',top:5},o||{});const auto=!o.subject||o.subject==='auto';if(o.math==null)o.math=auto;
  if(!auto&&!SUBJECTS[o.subject])throw new Error('과목 코드는 C1·C2·M1·M2·PS 중 하나');
  const t0=Date.now(),[M,rd]=await Promise.all([model(),read(src,o)]);
  return applyProfile(Object.assign(rankText(M,rd.text,rd.mathText,auto?null:o.subject,o.profile?60:o.top),{text:rd.text,mathText:rd.mathText,math:!!o.math,ms:Date.now()-t0,version:VER}),o.profile,o.top)}
/* 이미 읽은 글이 있으면 그림 없이 바로 (가벼움: 모델 3MB만) */
async function classifyText(text,o){o=Object.assign({subject:'auto',top:5,mathText:''},o||{});const M=await model();const auto=!o.subject||o.subject==='auto';
  return applyProfile(Object.assign(rankText(M,text,o.mathText,auto?null:o.subject,o.profile?60:o.top),{text,mathText:o.mathText,version:VER}),o.profile,o.top)}
async function ready(o){o=o||{};await Promise.all([model(),ocrLib(),o.math?mathLib():null]);return true}

window.QLEAR_ENGINE={version:VER,root:ROOT,classify,classifyText,read,ready,applyProfile,mergeProfiles,learnSplit,splitDecide,pickExamples,simText,names:NAMES,subjects:SUBJECTS,subjectOf:subj};
})();
