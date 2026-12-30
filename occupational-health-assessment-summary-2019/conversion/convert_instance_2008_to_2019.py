"""Converts an instance of the archetype of the occupational health assessment summary from the XML schema of
the first edition of EN ISO 13606 (EN13606-RM.xsd with TS14796-dataTypes.xsd) to the XML schema of the
2019 edition (ISO13606-2018-RM.xsd, version 20171110-FDIS), for the ADL 2 archetype
ISO-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v1.0.0. Each rule follows a difference between the
two schemas (see "Разлики между първото и второто издание.txt"):
  root COMPOSITION                                  -> EHR_EXTRACT (rm_id) holding the composition in compositions
  committal: ehr_system, time_committed             -> ehr_system and time_created of the extract
  committal: committer                              -> dropped (AUDIT_INFO of 2019 needs codes the source lacks)
  name, meaning, synthesised, uncertainty_expressed -> dropped (the 2019 schema has no such attributes)
  CLUSTER.structure_type, ITEM.item_category        -> dropped
  archetype_id atN                                  -> archetype_id root=<archetype id> extension=id(N+1)
  rc_id root/oid                                    -> rc_id root
  SIMPLE_TEXT originalText, language CS, charset    -> SIMPLE_TEXT value, language CODED_SIMPLE value; charset dropped;
                                                       leading and trailing white space of the text is removed and
                                                       each inner run becomes a single space
  CV codeValue, codingSchemeName, displayName       -> CODED_VALUE code, code_system, display_name
  PQ value, units CS                                -> PHYSICAL_QUANTITY value, unit CODED_SIMPLE value
  DATE date                                         -> DATE value
  ELEMENT with an IVLPQ value (low, high)           -> CLUSTER with an ELEMENT for each bound present
  a data value with a null flavor                   -> dropped: the 2019 schema has no null flavor, and the
                                                       ELEMENT stays without a value, which the check of the set allows (the value is optional)
The extract (rc_id, archetype_id, ehr_id) and the ELEMENT of each bound of an interval need identifiers the
source does not have. When the rc_id of the source composition is the placeholder oid_value, they get it too;
otherwise each is an OID under 2.25 from a UUID (version 5) of that rc_id and the role of the new identifier, so
a run on the same file gives the same instance. Every element of the source must be handled by a rule or be in
the list of dropped elements, and anything else, a processing instruction included, stops the run. The XML
comments between the nodes are kept, except the one just before a dropped value; all other comments are
dropped. Both are counted.
Usage: python convert_instance_2008_to_2019.py IN_2008.xml OUT_2019.xml ARCHETYPE_2019.adls"""
import re, sys, uuid, collections
from lxml import etree

src, dst, adl = sys.argv[1], sys.argv[2], sys.argv[3]
NS = 'http://EN13606-RM.xsd'
XSI = 'http://www.w3.org/2001/XMLSchema-instance'
XT = '{%s}type' % XSI
PLACEHOLDER = 'oid_value'

a2 = open(adl, encoding='utf-8').read()
ARCHETYPE_ID = re.search(r'^\s*(ISO-EN13606-[A-Z_]+\.[A-Za-z0-9_]+\.v\d+(?:\.\d+)*)\s*$', a2, re.M).group(1)
# node codes of the 2019 archetype with their classes, to check the mapping atN -> id(N+1)
NODES = {m.group(2): m.group(1) for m in re.finditer(r'\b([A-Z_]+)\[(id\d+)\]', a2)}
stats = collections.Counter()
def count(k, n=1): stats[k] += n

def L(e): return etree.QName(e).localname
def kids(e): return [c for c in e if isinstance(c.tag, str)]
def child(e, name):
    for c in kids(e):
        if L(c) == name: return c
    return None
def content(c, what):
    """the text of an element of simple content; a comment inside is dropped, any other child stops the run"""
    parts = [c.text or '']
    for x in c:
        if not isinstance(x, etree._Comment): raise SystemExit('%s has a child %s' % (what, x.tag))
        parts.append(x.tail or '')
    return ''.join(parts)

def text(e, name):
    c = child(e, name)
    return None if c is None else content(c, name).strip()

def at_to_id(at):
    m = re.fullmatch(r'at(\d{4})', at)
    if not m: raise SystemExit('unexpected archetype_id ' + at)
    nid = 'id%d' % (int(m.group(1)) + 1)
    if nid not in NODES: raise SystemExit('no node %s (from %s) in the 2019 archetype' % (nid, at))
    return nid

doc = etree.parse(src)
comp = doc.getroot()
if L(comp) != 'COMPOSITION': raise SystemExit('the root is not a COMPOSITION')
# comments: the ones between the nodes are kept, all others dropped and counted at the end; a processing
# instruction has no rule and stops the run
around = list(comp.itersiblings(preceding=True)) + list(comp.itersiblings())
if any(isinstance(x, etree._ProcessingInstruction) for x in list(comp.iter()) + around): raise SystemExit('a processing instruction')
comments_in = sum(1 for x in list(comp.iter()) + around if isinstance(x, etree._Comment))
comp_rc = text(child(child(comp, 'rc_id'), 'root'), 'oid')
placeholders = comp_rc == PLACEHOLDER
def new_oid(role):
    if placeholders: return PLACEHOLDER
    return '2.25.%d' % uuid.uuid5(uuid.NAMESPACE_OID, comp_rc + '/' + role).int

def ii(parent, name, root, ext=None):
    e = etree.SubElement(parent, name); e.set('root', root)
    if ext is not None: e.set('extension', ext)
    return e

def only(e, allowed, what):
    """stops the run on a child element no rule covers"""
    for c in e:
        if isinstance(c.tag, str) and L(c) not in allowed: raise SystemExit('%s child %s' % (what, L(c)))

def ident(e, what):
    """an II of the first edition (root OID, optional extension) as (root, extension)"""
    only(e, ('root', 'extension'), what)
    r = child(e, 'root'); only(r, ('oid',), what + ' root')
    return text(r, 'oid'), text(e, 'extension')

def rc_root(e):
    root, ext = ident(child(e, 'rc_id'), 'rc_id')
    if ext is not None: raise SystemExit('rc_id with an extension')
    return root

def coded_simple(c, scheme, what):
    """a CS of the first edition as the code alone: the code system must be the expected one"""
    only(c, ('codingSchemeName', 'codeValue'), what)
    if text(c, 'codingSchemeName') not in (None, scheme): raise SystemExit('%s code system %s' % (what, text(c, 'codingSchemeName')))
    if text(c, 'codingSchemeName') is not None: count('%s code system %s dropped' % (what, scheme))
    return text(c, 'codeValue')

DROPPED_RC = {'name', 'meaning', 'synthesised', 'uncertainty_expressed', 'structure_type', 'item_category'}

def conv_value(v, out_parent, name):
    """a data value of an ELEMENT, or a language/unit inside a data value"""
    t = v.get(XT)
    if child(v, 'nullFlavor') is not None:
        only(v, ('nullFlavor', 'codingSchemeName'), 'value with a null flavor')
        only(child(v, 'nullFlavor'), ('codeValue',), 'null flavor')
        if child(v, 'codingSchemeName') is not None: count('code system of a value with a null flavor dropped')
        count('data value with a null flavor dropped (%s)' % t); return None
    only(v, {'SIMPLE_TEXT': ('originalText', 'language', 'charset'), 'CV': ('codeValue', 'codingSchemeName', 'displayName'),
             'PQ': ('value', 'units'), 'DATE': ('date',)}.get(t, ()), 'value ' + str(t))
    if t == 'SIMPLE_TEXT':
        o = etree.SubElement(out_parent, name); o.set(XT, 'SIMPLE_TEXT')
        for c in kids(v):
            n = L(c)
            if n == 'originalText':
                raw = content(c, 'originalText')
                txt = ' '.join(raw.split())
                if txt != raw: count('SIMPLE_TEXT white space collapsed')
                o.set('value', txt); count('SIMPLE_TEXT originalText -> value')
            elif n == 'language':
                lg = etree.SubElement(o, 'language'); lg.set('value', coded_simple(c, 'ISO_639-1', 'language')); count('SIMPLE_TEXT language -> CODED_SIMPLE')
            elif n == 'charset': only(c, ('codingSchemeName', 'codeValue'), 'charset'); count('SIMPLE_TEXT charset dropped')
            else: raise SystemExit('SIMPLE_TEXT child ' + n)
        if o.get('value') is None: raise SystemExit('SIMPLE_TEXT without originalText')
        return o
    if t == 'CV':
        o = etree.SubElement(out_parent, name); o.set(XT, 'CODED_VALUE')
        for c in kids(v):
            n = L(c)
            if n == 'codeValue': o.set('code', content(c, n).strip())
            elif n == 'codingSchemeName': o.set('code_system', content(c, n).strip())
            elif n == 'displayName': o.set('display_name', content(c, n).strip())
            else: raise SystemExit('CV child ' + n)
        count('CV -> CODED_VALUE'); return o
    if t == 'PQ':
        o = etree.SubElement(out_parent, name); o.set(XT, 'PHYSICAL_QUANTITY')
        o.set('value', text(v, 'value'))
        u = child(v, 'units')
        etree.SubElement(o, 'unit').set('value', coded_simple(u, 'UCUM', 'unit'))
        for c in kids(v):
            if L(c) not in ('value', 'units'): raise SystemExit('PQ child ' + L(c))
        count('PQ -> PHYSICAL_QUANTITY'); return o
    if t == 'DATE':
        o = etree.SubElement(out_parent, name); o.set(XT, 'DATE'); o.set('value', text(v, 'date'))
        for c in kids(v):
            if L(c) != 'date': raise SystemExit('DATE child ' + L(c))
        count('DATE date -> value'); return o
    raise SystemExit('data value type ' + str(t))

def conv_rc(e, out_parent, name):
    """a record component (COMPOSITION, SECTION, ENTRY, CLUSTER, ELEMENT)"""
    t = e.get(XT) or L(e)
    at = content(child(e, 'archetype_id'), 'archetype_id').strip()
    nid = at_to_id(at)
    val = child(e, 'value')
    is_ivl = t == 'ELEMENT' and val is not None and val.get(XT) == 'IVLPQ'
    out_t = 'CLUSTER' if is_ivl else t
    if NODES[nid] != out_t: raise SystemExit('%s (%s) is %s in the archetype, %s in the instance' % (nid, at, NODES[nid], out_t))
    o = etree.SubElement(out_parent, name)
    o.set(XT, out_t)
    ii(o, 'rc_id', rc_root(e))
    ii(o, 'archetype_id', ARCHETYPE_ID, nid)
    count('archetype_id atN -> root and extension idN+1')
    for c in e:
        if not isinstance(c.tag, str):
            if isinstance(c, etree._Comment): o.append(etree.Comment(c.text))
            continue
        n = L(c)
        if n in ('archetype_id', 'rc_id'): continue
        if n in DROPPED_RC:
            count('%s dropped' % n)
            continue
        if n == 'committal': continue      # moved to the extract
        if n in ('content', 'members', 'items', 'parts'): conv_rc(c, o, n); continue
        if n == 'value':
            if is_ivl: conv_ivl(e, c, o); continue
            if conv_value(c, o, 'value') is None and len(o) and isinstance(o[-1], etree._Comment):
                o.remove(o[-1])
            continue
        raise SystemExit('%s child %s' % (t, n))
    return o

def conv_ivl(el, v, o):
    """the ELEMENT with the IVLPQ reference range becomes a CLUSTER with one ELEMENT per bound"""
    cl_id = at_to_id(content(child(el, 'archetype_id'), 'archetype_id').strip())
    # the two bound ELEMENTs of the cluster in the archetype, in the order low, high
    pos = re.search(r'CLUSTER\[%s\]' % cl_id, a2).end()
    inner = re.findall(r'ELEMENT\[(id\d+)\][^\n]*--\s*(\S+)', a2[pos:])[:2]
    role_id = {}
    for i, nm in inner:
        if nm.endswith('_LOW'): role_id['low'] = i
        elif nm.endswith('_HIGH'): role_id['high'] = i
    if set(role_id) != {'low', 'high'}: raise SystemExit('bounds of %s not found in the archetype' % cl_id)
    only(v, ('low', 'high', 'lowClosed', 'highClosed'), 'value IVLPQ')
    for c in kids(v):
        n = L(c)
        if n in ('low', 'high'):
            only(c, ('value', 'units'), 'IVLPQ ' + n)
            pe = etree.SubElement(o, 'parts'); pe.set(XT, 'ELEMENT')
            ii(pe, 'rc_id', new_oid('%s/%s/%s' % (rc_root(el), cl_id, n)))
            ii(pe, 'archetype_id', ARCHETYPE_ID, role_id[n])
            q = etree.SubElement(pe, 'value'); q.set(XT, 'PHYSICAL_QUANTITY'); q.set('value', text(c, 'value'))
            etree.SubElement(q, 'unit').set('value', coded_simple(child(c, 'units'), 'UCUM', 'unit'))
            count('IVLPQ %s -> ELEMENT with PHYSICAL_QUANTITY' % n)
        elif n in ('lowClosed', 'highClosed'): count('IVLPQ %s dropped' % n)
        else: raise SystemExit('IVLPQ child ' + n)
    count('ELEMENT with IVLPQ -> CLUSTER')

out = etree.Element('EHR_EXTRACT', nsmap={'xsi': XSI})
out.set('rm_id', 'ISO 13606-1:2019')
ii(out, 'rc_id', new_oid('ehr_extract/rc_id'))
ii(out, 'archetype_id', new_oid('ehr_extract/archetype_id'))
conv_rc(comp, out, 'compositions')
cm = child(comp, 'committal')
only(cm, ('ehr_system', 'time_committed', 'committer'), 'committal')
ehr_system, ehr_ext = ident(child(cm, 'ehr_system'), 'ehr_system')
only(child(cm, 'time_committed'), ('time',), 'time_committed')
time_committed = text(child(cm, 'time_committed'), 'time')
ident(child(cm, 'committer'), 'committer')
ii(out, 'ehr_system', ehr_system, ehr_ext); count('committal ehr_system -> extract ehr_system')
ii(out, 'ehr_id', new_oid('ehr_extract/ehr_id'))
etree.SubElement(out, 'time_created').set('value', time_committed); count('committal time_committed -> extract time_created')
count('committal committer dropped')
kept = sum(1 for x in out.iter() if isinstance(x, etree._Comment))
count('comment kept', kept); count('comment dropped', comments_in - kept)
etree.indent(out, space='    ')
xml = etree.tostring(out, xml_declaration=True, encoding='utf-8', standalone=True)
open(dst, 'wb').write(xml.replace(b"<?xml version='1.0' encoding='utf-8' standalone='yes'?>", b'<?xml version="1.0" encoding="utf-8" standalone="yes"?>'))
for k, v in sorted(stats.items()): print('%5d  %s' % (v, k))
