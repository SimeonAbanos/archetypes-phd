"""Minimal edits of the ADL 2 archetype that ADL Workbench 2.1 generates from the first-edition ADL 1.4
archetype of the occupational health assessment summary (EN ISO 13606:2008):
 1. rm_release in the header follows the BMM cen_en13606_0.9.5 (ADL Workbench writes 1.0.0);
 2. the date pattern yyyy-mm-dd on DATE.date, whose type is String in the RM, becomes the regular
    expression /[0-9]{4}-[0-9]{2}-[0-9]{2}/ with the same meaning;
 3. the placeholder "STRING[id9999]" that ADL Workbench writes for the ADL 1.4 constraint {/.*/}
    becomes /.*/ again.
Usage: python fix2008_adl2.py IN.adls OUT.adls"""
import re, sys
t = open(sys.argv[1], encoding='utf-8', newline='').read()
NL = '\r\n' if '\r\n' in t else '\n'
n = {}
t, n['rm_release'] = re.subn(r'rm_release=1\.0\.0', 'rm_release=0.9.5', t, count=1)
t, n['date'] = re.subn(r'(\bdate existence matches \{1\} matches \{)yyyy-mm-dd(\})', r'\1/[0-9]{4}-[0-9]{2}-[0-9]{2}/\2', t)
t, n['any string'] = re.subn(r'(\t*)([a-zA-Z_]+) matches \{' + re.escape(NL) + r'\t*STRING\[id9999\] ?' + re.escape(NL) + r'\t*\}',
                             lambda m: m.group(1) + m.group(2) + ' matches {/.*/}', t)
open(sys.argv[2], 'w', encoding='utf-8', newline='').write(t)
print(n)
