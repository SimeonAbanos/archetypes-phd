"""Leaves each DATE node of an archetype on EN ISO 13606 without inner constraint, so that ADL Workbench
2.1 can parse the archetype: its ADL 2 parser reads an object node of type DATE as the built-in primitive
type and does not accept attributes inside it. The format constraint of the date is lost in the archetype.
Usage: python awb_compat_dates.py IN.adls OUT.adls"""
import re, sys
t = open(sys.argv[1], encoding='utf-8', newline='').read()
pat = re.compile(r'(\t*DATE\[id\d+\] occurrences matches \{[^}]*\}) matches \{(\t-- [^\r\n]*)?\r?\n\t*(?:value|date) existence matches \{1\} matches \{/\[0-9\]\{4\}-\[0-9\]\{2\}-\[0-9\]\{2\}/\}\r?\n\t*\}')
t, n = pat.subn(lambda m: m.group(1) + (m.group(2) or ''), t)
open(sys.argv[2], 'w', encoding='utf-8', newline='').write(t)
print({'DATE nodes left without inner constraint': n})
