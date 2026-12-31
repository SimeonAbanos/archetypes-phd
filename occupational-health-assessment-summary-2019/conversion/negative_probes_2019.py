"""Builds the negative probes of the second-edition set of the occupational health assessment summary:
each probe is a copy of the converted third instance (instance-valid-converted-third-instance.xml) with one
defect, which a comment before the root element describes. Six break the XML schema of the reference model of
EN ISO 13606-1:2019 and should fail step 1; the others conform to it and should fail step 2.
Usage: python negative_probes_2019.py BASE.xml OUTDIR"""
import copy, os, sys, uuid
from lxml import etree

src, out = sys.argv[1], sys.argv[2]
XSI = 'http://www.w3.org/2001/XMLSchema-instance'
XT = '{%s}type' % XSI
SEM = 'Semantically invalid - step 2, against the archetype'
STR = 'Structurally invalid - step 1, against the reference model'
os.makedirs(out, exist_ok=True)

def load():
    return etree.parse(src, etree.XMLParser(remove_blank_text=True))

def node(t, code, n=0):
    """the n-th record component with this node code"""
    hits = [a.getparent() for a in t.iter('archetype_id') if a.get('extension') == code]
    if len(hits) <= n: raise SystemExit('no node %s' % code)
    return hits[n]

def fresh(e):
    """a copy of a record component whose rc_ids are new OIDs, so that the copy adds no second defect (the rc_id
    of every component is unique, EN ISO 13606-1:2019, 6.1.2)"""
    c = copy.deepcopy(e)
    for r in c.iter('rc_id'):
        r.set('root', '2.25.%d' % uuid.uuid5(uuid.NAMESPACE_OID, r.get('root') + '/copy').int)
    return c

def save(t, name, kind, what):
    root = t.getroot()
    root.addprevious(etree.Comment(' %s: %s ' % (kind, what)))
    etree.indent(t, space='    ')
    xml = etree.tostring(t, xml_declaration=True, encoding='utf-8', standalone=True)
    xml = xml.replace(b"<?xml version='1.0' encoding='utf-8' standalone='yes'?>", b'<?xml version="1.0" encoding="utf-8" standalone="yes"?>')
    open(os.path.join(out, name), 'wb').write(xml + b'\n')

probes = []
def probe(name, kind, what):
    def deco(f):
        probes.append((name, kind, what, f)); return f
    return deco

# ---------------------------------------------------------------- step 1: the reference model

@probe('instance-invalid-structural-rm-01-first-edition-text.xml', STR,
       'the first name is a text of the first edition - an originalText element instead of the value attribute')
def _(t):
    v = node(t, 'id4').find('value')
    txt = v.attrib.pop('value')
    o = etree.Element('originalText'); o.text = txt; v.insert(0, o)

@probe('instance-invalid-structural-rm-02-abstract-type.xml', STR,
       'the first name is of the abstract class ITEM, of which no instance may exist')
def _(t): node(t, 'id4').set(XT, 'ITEM')

@probe('instance-invalid-structural-rm-03-unknown-element.xml', STR,
       'the first name has the synthesised flag of the first edition, an element the 2019 schema does not have')
def _(t):
    e = node(t, 'id4'); s = etree.Element('synthesised'); s.text = 'true'
    e.find('archetype_id').addnext(s)

@probe('instance-invalid-structural-rm-04-namespace.xml', STR,
       'the root element is in the namespace of the first edition (http://EN13606-RM.xsd), which the 2019 schema does not have')
def _(t):
    for e in t.getroot().iter():
        if isinstance(e.tag, str) and not e.tag.startswith('{'): e.tag = '{http://EN13606-RM.xsd}' + e.tag
    etree.cleanup_namespaces(t.getroot(), top_nsmap={None: 'http://EN13606-RM.xsd', 'xsi': XSI})

@probe('instance-invalid-structural-rm-05-identifier-missing.xml', STR,
       'the composition has no rc_id, the identifier every record component must have')
def _(t):
    c = t.getroot().find('compositions'); c.remove(c.find('rc_id'))

@probe('instance-invalid-structural-rm-06-attribute-missing.xml', STR,
       'the first professional illness diagnosis is a coded value without code_system, an attribute the schema requires')
def _(t): del node(t, 'id303').find('value').attrib['code_system']

# ---------------------------------------------------------------- step 2: the archetype

@probe('instance-invalid-semantic-archetype-01-node-in-wrong-place.xml', SEM,
       'a copy of the EGN element (id16) is also in the general practitioner cluster, where the archetype does not place it')
def _(t):
    e = fresh(node(t, 'id16')); e.tag = 'parts'; node(t, 'id220').append(e)

@probe('instance-invalid-semantic-archetype-02-unknown-node.xml', SEM,
       'the phone of the general practitioner has the node code id9998, which the archetype does not define')
def _(t): node(t, 'id228').find('archetype_id').set('extension', 'id9998')

@probe('instance-invalid-semantic-archetype-03-wrong-class.xml', SEM,
       'the phone of the general practitioner (id228) is a CLUSTER without parts, where the archetype requires an ELEMENT')
def _(t):
    e = node(t, 'id228'); e.set(XT, 'CLUSTER'); e.remove(e.find('value'))

@probe('instance-invalid-semantic-archetype-04-occurrences.xml', SEM,
       'the first name (id4) occurs twice, the archetype allows it once')
def _(t): node(t, 'id4').addnext(fresh(node(t, 'id4')))

@probe('instance-invalid-semantic-archetype-05-node-missing.xml', SEM,
       'the middle name (id5), which the archetype requires, is missing')
def _(t):
    e = node(t, 'id5'); e.getparent().remove(e)

@probe('instance-invalid-semantic-archetype-06-cardinality.xml', SEM,
       'the employment duration (id269) holds three parts - the start and two ends of employment - the archetype allows two')
def _(t): node(t, 'id275').addnext(fresh(node(t, 'id275')))

@probe('instance-invalid-semantic-archetype-07-text-pattern.xml', SEM,
       'the EGN has nine digits, the archetype requires ten (/\\d{10}/)')
def _(t): node(t, 'id16').find('value').set('value', '850101123')

@probe('instance-invalid-semantic-archetype-08-text-list.xml', SEM,
       'the specimen of the biological monitoring is saliva, the archetype allows blood and urine (кръв, урина, blood, urine)')
def _(t): node(t, 'id617').find('value').set('value', 'saliva')

@probe('instance-invalid-semantic-archetype-09-language.xml', SEM,
       'the first name is in German (de), the archetype allows bg and en')
def _(t): node(t, 'id4').find('value').find('language').set('value', 'de')

@probe('instance-invalid-semantic-archetype-10-code.xml', SEM,
       'the CAS number of the agent is "lead", which does not match the pattern of CAS numbers')
def _(t): node(t, 'id609').find('value').set('code', 'lead')

@probe('instance-invalid-semantic-archetype-11-code-system.xml', SEM,
       'the first professional illness diagnosis is coded in ICD-9-CM (2.16.840.1.113883.6.103), '
       'the archetype requires ICD-10 (2.16.840.1.113883.6.3)')
def _(t): node(t, 'id303').find('value').set('code_system', '2.16.840.1.113883.6.103')

@probe('instance-invalid-semantic-archetype-12-data-type.xml', SEM,
       'the start of employment is a SIMPLE_TEXT, the archetype requires a DATE')
def _(t):
    v = node(t, 'id271').find('value'); d = v.get('value')
    v.set(XT, 'SIMPLE_TEXT'); v.set('value', d)

@probe('instance-invalid-semantic-archetype-13-date-format.xml', SEM,
       'the start of employment is 30.03.2017, the archetype requires the format yyyy-mm-dd')
def _(t): node(t, 'id271').find('value').set('value', '30.03.2017')

@probe('instance-invalid-semantic-archetype-14-unit.xml', SEM,
       'the lead in blood is given in mg/dL, the archetype allows ug/dL and umol/L')
def _(t): node(t, 'id619').find('value').find('unit').set('value', 'mg/dL')

@probe('instance-invalid-semantic-archetype-15-range.xml', SEM,
       'the humidity is 150 %, the archetype allows 0 to 100')
def _(t): node(t, 'id206').find('value').set('value', '150.0')

@probe('instance-invalid-semantic-archetype-16-reference-range-bound.xml', SEM,
       'the upper limit of the reference range in blood is given in mg/dL, the archetype allows ug/dL and umol/L')
def _(t): node(t, 'id630').find('value').find('unit').set('value', 'mg/dL')

@probe('instance-invalid-semantic-archetype-18-value-missing.xml', SEM,
       'the first name (id4) has no value, which the archetype requires')
def _(t):
    e = node(t, 'id4'); e.remove(e.find('value'))

@probe('instance-invalid-semantic-archetype-17-archetype-of-node.xml', SEM,
       'the first name names another archetype in its archetype_id')
def _(t): node(t, 'id4').find('archetype_id').set('root', 'ISO-EN13606-COMPOSITION.OtherSummary.v1.0.0')

for name, kind, what, f in probes:
    t = load(); f(t); save(t, name, kind, what)
print(len(probes), 'probes')
