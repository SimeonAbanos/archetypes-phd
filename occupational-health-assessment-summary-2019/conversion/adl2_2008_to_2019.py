"""Rewrites the ADL 2 form of the first-edition archetype of the occupational health assessment summary
(EN ISO 13606:2008, data types of CEN/TS 14796) as an ADL 2 archetype on the reference model of
EN ISO 13606-1:2019 (schema iso_en13606_2019.0.0). Each rule follows a difference between the two XML
schemas (see "Разлики между първото и второто издание.txt"):
  CLUSTER.structure_type, ELEMENT.item_category, SIMPLE_TEXT.charset   -> removed (no such attributes)
  SIMPLE_TEXT.originalText                                             -> SIMPLE_TEXT.value
  SIMPLE_TEXT.language: CS (codeValue, codingSchemeName)               -> CODED_SIMPLE (value)
  CV (codeValue, codingSchemeName, displayName)                        -> CODED_VALUE (code, code_system,
                                                                          display_name); the code system becomes its OID
  PQ (value, units: CS)                                                -> PHYSICAL_QUANTITY (value, unit: CODED_SIMPLE)
  DATE.date                                                            -> DATE.value
  ELEMENT with an IVLPQ value (lowClosed, highClosed)                  -> CLUSTER with two ELEMENTs (low and high limit)
The archetype id moves from CEN-EN13606 to ISO-EN13606 and rm_release to 2019.0.0. A term comment that
names the RM type of a retyped node (CV, PQ, ELEMENT, as LinkEHR writes them) follows the new type.
The description names Simeon Abanos as the original author of the second-edition variant (dated --date,
default today). The source archetype is named in other_details (derived_from) and, when the source has no
copyright, in copyright with its authors: --source-authors, by default the original author and the other
contributors of the source.
Usage: python adl2_2008_to_2019.py IN_2008.adls OUT_2019.adls [--date YYYY-MM-DD] [--source-authors TEXT]"""
import datetime, re, sys

src, dst = sys.argv[1], sys.argv[2]
opt = lambda name: sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None
SOURCE_AUTHORS = opt('--source-authors')
AUTHOR_DATE = opt('--date') or datetime.date.today().isoformat()
# the code systems of the first-edition archetype as the OIDs of the HL7 registry (terminology.hl7.org), since
# EN ISO 13606-1:2019 (7.2.6) names the code system of a CODED_VALUE with a UID; the same table is in
# convert_instance_2008_to_2019.py
CODE_SYSTEM_UID = {
    'CAS': ('2.16.840.1.113883.6.61', 'CAS Registry Number'),
    'ICD10_1998': ('2.16.840.1.113883.6.3', 'ICD-10'),
    'ICD10AE_1998': ('2.16.840.1.113883.6.3.1', 'ICD-10 American English'),
    'SNOMED-CT': ('2.16.840.1.113883.6.96', 'SNOMED CT'),
}
text = open(src, encoding='utf-8', newline='').read()
NL = '\r\n' if '\r\n' in text else '\n'
lines = text.split(NL)

def code_part(line):
    """line without a trailing ADL comment"""
    return re.sub(r'\s*--.*$', '', line)

class Node:
    def __init__(self, line):
        self.line = line; self.children = []; self.close = None
    def is_block(self):
        return self.close is not None
    def render(self, out):
        out.append(self.line)
        for c in self.children: c.render(out)
        if self.close is not None: out.append(self.close)

def parse(ls):
    root = Node(None); stack = [root]
    for ln in ls:
        cp = code_part(ln).rstrip()
        if cp.strip() == '}':
            stack[-1].close = ln; stack.pop(); continue
        n = Node(ln); stack[-1].children.append(n)
        if cp.endswith('{'):
            stack.append(n)
    assert len(stack) == 1, 'unbalanced braces'
    return root.children

OBJ = re.compile(r'^(\t*)([A-Z][A-Z_0-9]*)\[(id\d+)\](.*)$')
ATT = re.compile(r'^(\t*)([a-z_][a-zA-Z_0-9]*)\b(.*)$')
def obj_type(n):
    m = OBJ.match(n.line); return m.group(2) if m else None
def att_name(n):
    if OBJ.match(n.line): return None
    m = ATT.match(n.line); return m.group(2) if m else None
def set_type(n, new):
    m = OBJ.match(n.line); n.line = f'{m.group(1)}{new}[{m.group(3)}]{m.group(4)}'
def set_att(n, new):
    m = ATT.match(n.line); n.line = f'{m.group(1)}{new}{m.group(3)}'
def shift(n, d):
    """indent a subtree by d tabs"""
    if d > 0:
        n.line = '\t' * d + n.line
        if n.close is not None: n.close = '\t' * d + n.close
    for c in n.children: shift(c, d)

stats = {}
def count(k): stats[k] = stats.get(k, 0) + 1
removed_ids, new_terms = set(), []
retyped = {}   # id -> (old type, new type), to update term comments that name the type

def ids_in(n):
    s = set(re.findall(r'\[(id\d+)\]', n.line))
    for c in n.children: s |= ids_in(c)
    return s

def to_coded_simple(cs):
    """CS (codeValue, codingSchemeName) -> CODED_SIMPLE (value)"""
    set_type(cs, 'CODED_SIMPLE')
    kept = []
    for a in cs.children:
        an = att_name(a)
        if an == 'codeValue': set_att(a, 'value'); kept.append(a)
        elif an == 'codingSchemeName': count('codingSchemeName dropped (CODED_SIMPLE)')
        else: raise ValueError('unexpected attribute in CS: ' + a.line)
    cs.children = kept

def walk(n, parent_type):
    t = obj_type(n)
    if t:
        if t == 'CV':
            retyped[OBJ.match(n.line).group(3)] = ('CV', 'CODED_VALUE')
            set_type(n, 'CODED_VALUE'); count('CV -> CODED_VALUE')
            for a in n.children:
                an = att_name(a)
                ren = {'codeValue': 'code', 'codingSchemeName': 'code_system', 'displayName': 'display_name'}
                if an in ren: set_att(a, ren[an])
                else: raise ValueError('unexpected attribute in CV: ' + a.line)
                if an == 'codingSchemeName':
                    m = re.fullmatch(r'(\t*code_system(?: existence matches \{[^}]*\})? matches \{)"([^"]+)"(\})',
                                     a.line)
                    if not m or m.group(2) not in CODE_SYSTEM_UID:
                        raise ValueError('code system without an OID: ' + a.line)
                    oid, name = CODE_SYSTEM_UID[m.group(2)]
                    a.line = '%s"%s"%s\t-- %s' % (m.group(1), oid, m.group(3), name); count('code system -> OID')
            return
        if t == 'PQ':
            retyped[OBJ.match(n.line).group(3)] = ('PQ', 'PHYSICAL_QUANTITY')
            set_type(n, 'PHYSICAL_QUANTITY'); count('PQ -> PHYSICAL_QUANTITY')
            for a in n.children:
                an = att_name(a)
                if an == 'units':
                    set_att(a, 'unit')
                    for cs in a.children: to_coded_simple(cs)
                elif an != 'value': raise ValueError('unexpected attribute in PQ: ' + a.line)
            return
        new_children = []
        for a in n.children:
            an = att_name(a)
            if (t, an) in (('CLUSTER', 'structure_type'), ('ELEMENT', 'item_category'), ('SIMPLE_TEXT', 'charset')):
                removed_ids.update(ids_in(a)); count(f'{t}.{an} removed'); continue
            if (t, an) == ('SIMPLE_TEXT', 'originalText'): set_att(a, 'value'); count('SIMPLE_TEXT.originalText -> value')
            if (t, an) == ('SIMPLE_TEXT', 'language'):
                for cs in a.children:
                    if obj_type(cs) == 'CS': to_coded_simple(cs); count('SIMPLE_TEXT.language CS -> CODED_SIMPLE')
            if (t, an) == ('DATE', 'date'): set_att(a, 'value'); count('DATE.date -> value')
            new_children.append(a)
        n.children = new_children
        for a in n.children:
            for c in a.children: walk(c, t)
    else:
        for c in n.children: walk(c, parent_type)

tree = None
# split sections
di = lines.index('definition'); ti = lines.index('terminology')
head, defn, term = lines[:di + 1], lines[di + 1:ti], lines[ti:]
tree = parse(defn)

max_id = max(int(x) for x in re.findall(r'\[id(\d+)\]', NL.join(defn)) if int(x) < 9000)
next_id = [max_id]
def new_id():
    next_id[0] += 1; return f'id{next_id[0]}'

def convert_ivl(n):
    """ELEMENT whose value is an IVLPQ -> CLUSTER with an ELEMENT for each limit"""
    for i, a in enumerate(n.children):
        if att_name(a) in ('items', 'parts', 'content', 'members', 'value'):
            for j, c in enumerate(a.children):
                if obj_type(c) == 'ELEMENT':
                    vals = [v for v in c.children if att_name(v) == 'value']
                    ivl = [o for v in vals for o in v.children if obj_type(o) == 'IVLPQ']
                    if ivl:
                        a.children[j] = ivl_cluster(c, ivl[0]); count('ELEMENT with IVLPQ -> CLUSTER of two ELEMENTs')
                        continue
                convert_ivl(c)
        else:
            for c in a.children: convert_ivl(c)

def ivl_cluster(el, ivl):
    m = OBJ.match(el.line); ind = m.group(1)
    removed_ids.add(OBJ.match(ivl.line).group(3))
    retyped[m.group(3)] = ('ELEMENT', 'CLUSTER')
    cl = Node(f'{ind}CLUSTER[{m.group(3)}]{m.group(4)}'); cl.close = el.close
    parts = Node(f'{ind}\tparts cardinality matches {{0..2; unordered; unique}} matches {{'); parts.close = f'{ind}\t}}'
    cl.children = [parts]
    for lim in ('low', 'high'):
        att = [a for a in ivl.children if att_name(a) == lim][0]
        pq = att.children[0]
        nid = new_id(); name = 'REFERENCE_RANGE_' + lim.upper()
        new_terms.append((nid, name, ('Lower' if lim == 'low' else 'Upper') + ' limit of the reference range'))
        e = Node(f'{ind}\t\tELEMENT[{nid}] occurrences matches {{0..1}} matches {{\t-- {name}'); e.close = f'{ind}\t\t}}'
        v = Node(f'{ind}\t\t\tvalue matches {{'); v.close = f'{ind}\t\t\t}}'
        # pq sits 2 tabs deeper than ELEMENT.value in the IVLPQ, under the new value it sits 1 tab deeper
        shift_by = (len(ind) + 4) - (len(pq.line) - len(pq.line.lstrip('\t')))
        if shift_by > 0: shift(pq, shift_by)
        elif shift_by < 0: unshift(pq, -shift_by)
        v.children = [pq]; e.children = [v]; parts.children.append(e)
    for a in ivl.children:
        if att_name(a) in ('lowClosed', 'highClosed'): count(f'IVLPQ.{att_name(a)} dropped')
    return cl

def unshift(n, d):
    n.line = n.line[d:] if n.line.startswith('\t' * d) else n.line
    if n.close is not None and n.close.startswith('\t' * d): n.close = n.close[d:]
    for c in n.children: unshift(c, d)

for n in tree: convert_ivl(n)
for n in tree: walk(n, None)

out_def = []
for n in tree: n.render(out_def)

# header: second-edition identifier and rm_release. Simeon Abanos becomes the original author. The source
# archetype is named in other_details (derived_from); when the source carries no copyright, a copyright is
# written that names the source and its authors (--source-authors, by default the original author and the
# other contributors of the source). The other contributors of the source are not kept as contributors of
# the variant; when the source has a copyright of its own, the variant keeps it and gets no new one.
h = NL.join(head)
h, k = re.subn(r'\n\tother_contributors = <[^\r\n]*>\r?(?=\n)', '', h)
if k: count('other_contributors of the source removed')
h, k = re.subn(r'archetype \(adl_version=2\.1\.0; rm_release=0\.9\.5(?:; generated)?\)', 'archetype (adl_version=2.1.0; rm_release=2019.0.0)', h); assert k == 1
m = re.search(r'^\tCEN-EN13606-([A-Z_]+)\.([A-Za-z0-9_]+)\.v(\d+)((?:\.\d+)*)(?=\r?\n)', h, re.M); assert m
src_id = 'CEN-EN13606-%s.%s.v%s' % (m.group(1), m.group(2), m.group(3))
h = h.replace(m.group(0), '\tISO-EN13606-%s.%s.v%s%s' % m.groups(), 1)
am = re.search(r'(\toriginal_author = <' + re.escape(NL) + r')(.*?)(' + re.escape(NL) + r'\t>)', h, re.S); assert am
src_author = re.search(r'\["name"\] = <"([^"]*)">', am.group(2)).group(1)
src_year = re.search(r'\["date"\] = <"(\d{4})', am.group(2))
h = h.replace(am.group(0), am.group(1) + NL.join([
    '\t\t["date"] = <"%s">' % AUTHOR_DATE,
    '\t\t["name"] = <"Simeon Abanos">',
    '\t\t["organisation"] = <"FMI, Sofia University St. Kliment Ohridski">']) + am.group(3), 1)
if '\tcopyright = <' not in h:
    contrib = re.search(r'\n\tother_contributors = <(.*)>\r?\n', NL.join(head))
    names = [src_author] + ([n.split(',')[0].strip() for n in re.findall(r'"([^"]*)"', contrib.group(1))] if contrib else [])
    by = SOURCE_AUTHORS or ' and '.join(names)
    cp = '\tcopyright = <"Simeon Abanos, FMI, Sofia University St. Kliment Ohridski, from %s by %s%s">' % (
        src_id, by, (', ' + src_year.group(1)) if src_year else '')
    pos = h.index(am.group(1)) + len(am.group(1))
    end = h.index(NL + '\t>', pos) + len(NL + '\t>')
    h = h[:end] + NL + cp + h[end:]
items = ['\t\t["derived_from"] = <"%s (EN ISO 13606:2008, ADL 1.4)">' % src_id,
         '\t\t["reference_model"] = <"EN ISO 13606-1:2019, BMM iso_en13606_2019.0.0 built from the XML schema ISO13606-2018-RM.xsd (20171110-FDIS, en13606.org)">']
od = re.search(r'\tother_details = <' + re.escape(NL), h)
if od:
    h = h[:od.end()] + NL.join(items) + NL + h[od.end():]
else:
    hl = h.split(NL)
    di2 = hl.index('definition')
    # insert before the blank line that precedes "definition"
    hl[di2 - 1:di2 - 1] = ['\tother_details = <'] + items + ['\t>']
    h = NL.join(hl)

# terminology: drop the terms of removed nodes, add the new ones
t = NL.join(term)
for rid in sorted(removed_ids):
    t, k = re.subn(r'\t\t\t\["' + rid + r'"\] = <' + re.escape(NL) + r'.*?' + re.escape(NL) + r'\t\t\t>' + re.escape(NL), '', t, flags=re.S)
    if k: count('term definition removed')
# term comments that name the RM type of a retyped node (as LinkEHR writes them) follow the new type
for rid, (old, new) in retyped.items():
    t, k = re.subn(r'(\t\t\t\["' + rid + r'"\] = <' + re.escape(NL) + r'(?:\t\t\t\t[^\r\n]*' + re.escape(NL) + r')*?\t\t\t\tcomment = <")' + old + r'(">)', r'\g<1>' + new + r'\g<2>', t, count=1)
    if k: count('term comment naming the type updated')
ins = ''.join(f'\t\t\t["{i}"] = <{NL}\t\t\t\ttext = <"{nm}">{NL}\t\t\t\tdescription = <"{d}">{NL}\t\t\t>{NL}' for i, nm, d in new_terms)
t = re.sub(r'(' + re.escape(NL) + r'\t\t>' + re.escape(NL) + r'\t>)', NL + ins.rstrip(NL) + r'\1', t, count=1)
res = h + NL + NL.join(out_def) + NL + t
open(dst, 'w', encoding='utf-8', newline='').write(res)
for k, v in sorted(stats.items()): print(f'{v:4d}  {k}')
print('new ids', new_terms, 'removed ids', len(removed_ids))
