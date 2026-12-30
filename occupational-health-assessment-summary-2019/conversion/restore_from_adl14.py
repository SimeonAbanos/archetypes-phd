"""Restores in the ADL 2 archetype what ADL Workbench 2.1 drops or changes when it converts the first-edition
ADL 1.4 archetype of the occupational health assessment summary:
  1. the cardinality of container attributes (bounds, ordered/unordered, unique);
  2. the assumed value of a real interval (WIND_SPEED_VALUE: 4.9E-324 became 0.0);
  3. the "comment" of the term definitions.
It also copies the other contributors of the source description (other_contributors) when the ADL 2 archetype
lacks them, since they were added to the source after ADL Workbench converted it.
Nodes are matched by code: ADL Workbench renumbers atN as id(N+1); each pair is checked by the node
name in the ADL comment of the node line, where both sides give one, and a restored term comment by the
term text.
Usage: python restore_from_adl14.py SOURCE.adl IN.adls OUT.adls"""
import re, sys
src14, src2, dst = sys.argv[1], sys.argv[2], sys.argv[3]
t14 = open(src14, encoding='utf-8', newline='').read()
t2 = open(src2, encoding='utf-8', newline='').read()
NL = '\r\n' if '\r\n' in t2 else '\n'
OBJ14 = re.compile(r'^\s*([A-Z][A-Z_0-9]*)\[(at\d+)\][^-]*?(?:--\s*(.*))?$')
OBJ2 = re.compile(r'^\s*([A-Z][A-Z_0-9]*)\[(id\d+)\][^-]*?(?:--\s*(.*))?$')
ATT = re.compile(r'^(\s*)([a-z_][a-zA-Z_0-9]*)\b(.*)$')

def scan(lines, OBJ):
    """yields (index, owner_code, owner_name, attr_name, line) for attribute lines and keeps a stack by indentation"""
    stack = []
    for i, ln in enumerate(lines):
        s = ln.rstrip()
        if not s.strip(): continue
        ind = len(s) - len(s.lstrip())
        while stack and stack[-1][0] >= ind: stack.pop()
        m = OBJ.match(s)
        if m:
            stack.append((ind, 'C', m.group(2), (m.group(3) or '').strip())); continue
        a = ATT.match(s)
        if a and s.strip() != '}':
            owners = [x for x in stack if x[1] == 'C']
            if owners:
                yield i, owners[-1][2], owners[-1][3], a.group(2), ln
            stack.append((ind, 'A', a.group(2), ''))

def defn(text):
    head, rest = text.split(NL + 'definition' + NL, 1)
    body = re.split(NL + r'(?:ontology|terminology)' + NL, rest, maxsplit=1)[0]
    return body
d14 = defn(t14).split('\r\n' if '\r\n' in t14 else '\n')
L2 = t2.split(NL)
i_def = L2.index('definition'); i_term = L2.index('terminology')
d2 = L2[i_def + 1:i_term]

def to_id(at): return 'id%d' % (int(at[2:]) + 1)
src = {}
for i, owner, oname, att, ln in scan(d14, OBJ14):
    src[(to_id(owner), att)] = (oname, ln)
stats = {'cardinality restored': 0, 'assumed value restored': 0, 'name mismatch': 0}
for i, owner, oname, att, ln in scan(d2, OBJ2):
    if (owner, att) not in src: continue
    oname14, ln14 = src[(owner, att)]
    if oname14 != oname and oname14 and oname:
        stats['name mismatch'] += 1; print('NAME MISMATCH', owner, oname14, oname); continue
    c = re.search(r'cardinality matches (\{[^}]*\})', ln14)
    if c and 'cardinality' not in ln:
        m = re.match(r'^(\s*[a-z_][a-zA-Z_0-9]*)((?: existence matches \{[^}]*\})?)(.*)$', ln)
        d2[i] = m.group(1) + m.group(2) + ' cardinality matches ' + c.group(1) + m.group(3)
        stats['cardinality restored'] += 1
    a14 = re.search(r'matches \{(\|[^|]*\|); ([^}]*)\}', ln14)
    a2 = re.search(r'matches \{(\|[^|]*\|); ([^}]*)\}', ln)
    if a14 and a2 and a14.group(1) == a2.group(1) and a14.group(2) != a2.group(2):
        d2[i] = ln.replace(a2.group(0), 'matches {%s; %s}' % (a14.group(1), a14.group(2)))
        stats['assumed value restored'] += 1
        print('assumed', owner, a2.group(2), '->', a14.group(2))

# term comments
onto14 = re.split(r'\r?\nontology\r?\n', t14, maxsplit=1)[1]
terms14 = {}
for m in re.finditer(r'\["(at\d+)"\] = <\s*text = <"((?:[^"\\]|\\.)*)">\s*description = <"((?:[^"\\]|\\.)*)">(?:\s*comment = <"((?:[^"\\]|\\.)*)">)?', onto14, re.S):
    terms14[m.group(1)] = (m.group(2), m.group(4))
term2 = NL.join(L2[i_term:])
def add_comment(m):
    code, text = m.group(2), m.group(4)
    at = 'at%04d' % (int(code[2:]) - 1)
    t = terms14.get(at)
    if not t or t[1] is None or 'comment = <' in m.group(0): return m.group(0)
    if t[0] != text:
        stats['name mismatch'] += 1; print('TERM MISMATCH', code, t[0], text); return m.group(0)
    stats['comment restored'] = stats.get('comment restored', 0) + 1
    return m.group(0) + NL + m.group(1) + '\tcomment = <"' + t[1] + '">'
term2 = re.sub(r'(\t\t\t)\["(id\d+)"\] = <' + re.escape(NL) + r'\t\t\t\ttext = <"((?:[^"\\]|\\.)*)">' + re.escape(NL) + r'\t\t\t\tdescription = <"(?:[^"\\]|\\.)*">',
               lambda m: add_comment(type('M', (), {'group': lambda self, k: {0: m.group(0), 1: m.group(1), 2: m.group(2), 4: m.group(3)}[k]})()), term2)
# the other contributors of the ADL 1.4 description, after the original author
head2 = L2[:i_def + 1]
m14 = re.search(r'^\s*other_contributors = (<.*>)\s*$', t14, re.M)
if m14 and not any(l.lstrip().startswith('other_contributors') for l in head2):
    k = head2.index('\toriginal_author = <')
    while head2[k] != '\t>': k += 1
    head2.insert(k + 1, '\tother_contributors = ' + m14.group(1))
    stats['other contributors copied'] = 1
out = NL.join(head2 + d2) + NL + term2
open(dst, 'w', encoding='utf-8', newline='').write(out)
print(stats)
