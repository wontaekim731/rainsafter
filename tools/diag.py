#!/usr/bin/env python3
"""QLEAR 상태 보고 핀 읽기: 시험판/앱이 1분마다 Firebase pubs/<익명 id> (kind='qlear-diag')에 올린 진행 상태를 최신순으로 보여 줌.
python3 tools/diag.py [개수]"""
import json, sys, urllib.request
K = 'AIzaSyBptnht_TuoG15P3CUQ8ZgpeBBD3j_-JfU'
B = 'https://firestore.googleapis.com/v1/projects/qlear-4dc2f/databases/(default)/documents'
def post(url, body, tok=None):
    h = {'Content-Type': 'application/json'}
    if tok: h['Authorization'] = 'Bearer ' + tok
    return json.load(urllib.request.urlopen(urllib.request.Request(url, json.dumps(body).encode(), h)))
tok = post('https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=' + K, {'returnSecureToken': True})['idToken']
n = int(sys.argv[1]) if len(sys.argv) > 1 else 5
q = {'structuredQuery': {'from': [{'collectionId': 'pubs'}], 'where': {'fieldFilter': {'field': {'fieldPath': 'kind'}, 'op': 'EQUAL', 'value': {'stringValue': 'qlear-diag'}}}, 'limit': 50}}
rows = [r['document'] for r in post(B + ':runQuery', q, tok) if 'document' in r]
rows.sort(key=lambda d: d['fields'].get('at', {}).get('timestampValue', ''), reverse=True)
for d in rows[:n]:
    f = d['fields']; j = json.loads(f.get('j', {}).get('stringValue', '{}'))
    print('==', f.get('at', {}).get('timestampValue'), f.get('aca', {}).get('stringValue', ''), d['name'].split('/')[-1][:8])
    print(json.dumps(j, ensure_ascii=False, indent=1))
