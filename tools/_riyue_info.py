# -*- coding: utf-8 -*-
import json
d = json.load(open('tools/master_skills_raw.json', encoding='utf-8'))
riyue = [e for e in d if e.get('family') == '日月神教']
for e in riyue:
    name = e.get('name') or '?'
    print('=== %s (%s) ===' % (e['file'], name))
    print('  create_family:', e.get('create_family'))
    print('  permit_recruit_first:', e.get('permit_recruit_first'), 'permit_recruit_called:', e.get('permit_recruit_called'))
    ab = e.get('attempt_body', '')
    if ab:
        print('  attempt_body:', ab[:500].replace('\n', ' | '))
    aq = e.get('ask_functions', [])
    if aq:
        print('  ask_functions:', aq)
    it = e.get('inquiry_topics', [])
    if it:
        print('  inquiry_topics:', it)
    nt = e.get('no_teach', [])
    if nt:
        print('  no_teach:', nt)
    print()
