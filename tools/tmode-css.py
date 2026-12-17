# v12-10.113: 선생님 화면에서 온 문제 은행(html.tm)은 선생님 화면 색(lite 'nj:theme')을 따른다.
# start.html 첫 <style> 안의 정해진 색(#fff, #2F5BFF, 슬레이트 회색)을 CSS 변수로 바꾼 'html.tm' 규칙을 만들어
# <style id="tmCss"> ... </style> 사이에 넣는다. 다시 만들 때: python3 tools/tmode-css.py
import re
P='start.html'
s=open(P,encoding='utf-8').read()
css=re.search(r'<style>(.*?)</style>',s,re.S).group(1)
SOFT='var(--tm-soft)';ASOFT='var(--tm-asoft)';AINK='var(--tm-aink)'
ACC={'#2F5BFF','#1F6FEB','#1F5BD0','#1E40FF','#3B5BDB','#1D4ED8','#1E40AF'}
BG={'#FFF':'var(--paper)','#FFFFFF':'var(--paper)','#FAFAFB':'var(--paper)','#F6F7F9':'var(--bg)',
    **{k:SOFT for k in ['#F8FAFC','#F1F5F9','#EEF1F6','#EEF2F6','#EEF1F4','#EEF0F4','#F8FAFF']},
    '#E2E8F0':'var(--line)','#CBD5E1':'var(--line)',**{k:'var(--omr)' for k in ACC},
    **{k:ASOFT for k in ['#EEF2FF','#E6ECFF','#F5F7FF','#EEF5FF','#DBEAFE','#E0E7FF']}}
FG={'#0F172A':'var(--ink)','#1E293B':'var(--ink)','#334155':'var(--ink)','#475569':'var(--muted)','#64748B':'var(--muted)','#94A3B8':'var(--muted)',
    **{k:AINK for k in ACC|{'#1E3A8A'}}}
BD={**{k:'var(--line)' for k in ['#E2E8F0','#CBD5E1','#EEF2F6','#F1F5F9','#DDD']},**{k:'var(--omr)' for k in ACC},
    **{k:'color-mix(in srgb,var(--omr) 40%,var(--paper))' for k in ['#C7D2FE','#93A9FF','#93A6FF']}}
HEX=re.compile(r'#[0-9A-Fa-f]{6}\b|#[0-9A-Fa-f]{3}\b')
def conv(prop,val,ruleBgAcc):
    p=prop.strip().lower()
    if p in('background','background-color'):M=BG
    elif p=='color':
        if ruleBgAcc and HEX.sub(lambda m:m.group(0).upper(),val).strip().startswith('#FFF'):return 'var(--on-acc,#fff)'+(' !important' if 'important' in val else '')
        M=FG
    elif p.startswith('border') or p.startswith('outline'):M=BD
    else:return None
    hit=[False]
    def r(m):
        k=m.group(0).upper()
        if k in M:hit[0]=True;return M[k]
        return m.group(0)
    v=HEX.sub(r,val)
    return v if hit[0] else None
def rules(t):
    out=[];i=0;n=len(t)
    while i<n:
        j=t.find('{',i)
        if j<0:break
        sel=t[i:j].strip()
        # find matching brace
        d=0;k=j
        while k<n:
            if t[k]=='{':d+=1
            elif t[k]=='}':
                d-=1
                if d==0:break
            k+=1
        body=t[j+1:k];i=k+1
        sel=re.sub(r'/\*.*?\*/','',sel,flags=re.S).strip()
        if sel.startswith('@media') or sel.startswith('@supports'):
            inner=rules(body)
            if inner:out.append(sel+'{'+''.join(inner)+'}')
            continue
        if sel.startswith('@'):continue
        decls=[d for d in re.sub(r'/\*.*?\*/','',body,flags=re.S).split(';') if ':' in d]
        bgacc=any(re.match(r'\s*background(-color)?\s*$',d.split(':',1)[0],re.I) and any(h.upper() in ACC for h in HEX.findall(d)) for d in decls)
        nd=[]
        for d in decls:
            pr,va=d.split(':',1);c=conv(pr,va,bgacc)
            if c:nd.append(pr.strip()+':'+c.strip())
        if nd:
            ss=','.join('html.tm '+x.strip() if not x.strip().startswith(('html','body')) else re.sub(r'^(html|body)','html.tm body' if x.strip().startswith('body') else 'html.tm',x.strip(),1) for x in sel.split(','))
            out.append(ss+'{'+';'.join(nd)+'}')
    return out
gen='\n'.join(rules(css))
extra=('html.tm{--tm-soft:color-mix(in srgb,var(--ink) 5%,var(--paper));--tm-asoft:color-mix(in srgb,var(--omr) 13%,var(--paper));--tm-aink:color-mix(in srgb,var(--omr) 72%,var(--ink))}\n'
 'html.tm body{background:var(--bg);color:var(--ink);font-family:"Pretendard Variable",Pretendard,"Noto Sans KR","Apple SD Gothic Neo",system-ui,sans-serif}\n'
 'html.tm .tseg{background:var(--line)}html.tm .tseg button.on{background:var(--paper);color:var(--tm-aink)}\n'
 'html.tm input,html.tm select,html.tm textarea{background:var(--paper);color:var(--ink);border-color:var(--line)}\n')
tail='html.tm .ttabs{background:var(--bg);border-bottom-color:var(--line)}html.tm .tseg{background:var(--line)}html.tm .tseg button.on{background:var(--paper);color:var(--tm-aink)}html.tm .tseg button{color:var(--muted)}@media(min-width:801px){html.tm .tseg{background:none}html.tm .tseg button.on{background:var(--tm-asoft);box-shadow:none}html.tm .ttabs{border-right:1px solid var(--line);border-bottom:0}}'
blk='<style id="tmCss">\n'+extra+gen+'\n'+tail+'\n</style>'
if '<style id="tmCss">' in s:s=re.sub(r'<style id="tmCss">.*?</style>',lambda m:blk,s,count=1,flags=re.S)
else:
    i=s.index('</style>')+len('</style>');s=s[:i]+'\n'+blk+s[i:]
open(P,'w',encoding='utf-8').write(s)
print(len(gen.splitlines()),'rules')
