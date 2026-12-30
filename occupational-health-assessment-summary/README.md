# Occupational Health Assessment Summary (EN ISO 13606)

`CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v1`, in the file
`CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v3EN.adl`

The archetype, the three instances and the XML schemas of the reference model and its data types come from the
repository of Prof. Evgeniy Krastev,
[github.com/euggit/EN13606-archetypes](https://github.com/euggit/EN13606-archetypes). That repository accompanies

> Evgeniy Krastev, Dimitar Tcharaktchiev, Petko Kovachev, Simeon Abanos, **Occupational Health Assessment Summary
> Designed for Semantic Interoperability**, *International Journal of Medical Informatics*, vol. 178, 2023, Art.
> No. 105207. DOI: [10.1016/j.ijmedinf.2023.105207](https://doi.org/10.1016/j.ijmedinf.2023.105207). PMID: 37688835.

The updates here refine the structure, naming and value constraints of the published version. With them, the three
instances are valid in both steps, and the values of the case study are recorded with matching data types. The
original repository, whose history keeps the published version, has the same updates.

## Updates

The main changes concern the hierarchy of the nodes and the data types:

- `CHEMICAL_AGENTS` may repeat, one cluster per agent. It holds the CAS number of the agent as a coded value (CV) and
  its concentration in air as a physical quantity (PQ).
- `PERIODIC_MEDICAL_EXAMS` has a `BIOLOGICAL_MONITORING` cluster with the agent, the specimen, the result (PQ) and the
  reference range as an interval of physical quantities (IVLPQ).
- In the instances `...v3EN.xml` and `...v3EN_SAdata.xml`, each job is in its own employment section.
- In the instances, each diagnosis is a coded value (CV) with a code from a coding scheme the archetype allows. Where no
  diagnosis is recorded, the value has the null flavor NI (no information).
- The instances record the lead exposure case from the publication: lead (CAS number 7439-92-1) at 120 μg/m³ in air,
  55 μg/dL in blood with an upper limit of 25 μg/dL, and 0.25 μmol/L in urine with an upper limit of 0.10 μmol/L.
- As in the publication, the case is recorded in the periodic medical exams of the first job: the blood lead level in
  the fourth year of employment, and three months later the urine lead level, the diagnosis G62.2 and the conclusion of
  the occupational health service on the obligatory periodic exam. In `...v3EN.xml` and `...v3EN_SAdata.xml`, the
  periodic medical exams of the second job record no biological monitoring and no diagnosis.
- In the archetype, the structure type of the general practitioner cluster (`at0219`) is STRC01 (list), as in the
  published instances: the cluster holds elements, not the rows of a table (STRC02).

In the three published instances, the record component identifiers (`rc_id`) and the elements outside the case keep
placeholder values: `oid_value` for identifiers, `originalText_value` for texts and generated dates.

## Files

| File | Content |
| --- | --- |
| `1-reference-model/EN13606-RM.xsd`, `TS14796-dataTypes.xsd` | the XML schemas of the RM and of its data types; see [NOTICE.md](../NOTICE.md) |
| `2-archetypes/CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v3EN.adl` | the archetype |
| `3-instances/...v3EN.xml`, `...v3EN_SAdata.xml`, `instanceCOMPOSITION... - instance.xml` | the three published instances |
| `3-instances/instance-invalid-structural-rm.xml` | the third instance without `rc_id` |
| `3-instances/instance-invalid-semantic-archetype.xml` | the third instance with a Bulgarian personal identification number (EGN) of nine digits instead of ten |
| `3-instances/negative-probes/` | 22 more copies of the third instance, each with one defect |
| `3-instances/instance-valid-generated-lead-exposure.xml` | the instance the generator builds from the data of the lead exposure case |
| `3-instances/generation/generate-instance.ps1` | the instance generator: builds an instance from the archetype, the XML schema of the RM and a data file |
| `3-instances/generation/lead-exposure-case.json` | the data of the lead exposure case, keyed by the codes of the nodes |
| `3-instances/generation/generate-instance.cmd` | runs the generator for this folder |

## Generation of instances

`3-instances/generation/generate-instance.ps1` builds an EN ISO 13606 instance for the XML schema of the first edition
from an archetype in ADL 1.4 as LinkEHR Studio writes it. The archetype gives the nodes, their classes, codes and number
of occurrences, and the constraints on the values. The XML schema of the RM gives the order of the elements and what
every record component and data value must contain, such as its name, identifier or committal. The data file gives the
values of a case, nested along the tree of the archetype and keyed by the codes of the nodes: a list stands for a node
that repeats, a plain string for a text or a date, and an object with `_type` and the fields of the data type for a
coded value or a quantity.

A node without data is written only when the archetype requires it, with a value the archetype allows; with `-AllNodes`,
every optional node is also written once. The generator warns when a required value has no data. Where the archetype
allows any data value, the class comes from `_type` or from the kind of the value. A text without a language in the data
gets the language of its script, bg for Cyrillic and en for Latin, when the archetype allows both. The names of the
nodes are in the original language of the archetype unless `-Language` gives another.

The identifiers are OIDs under 2.25: each is a UUID in the version 5 layout, taken from a SHA-1 hash of the archetype
identifier, the time of the case, the content of the data file and a counter. Different cases therefore get different
identifiers, and any change to the data file, even to its line endings, changes them. The time of the case is the
`time` field of the data file; without it, the generator takes the current time and every run gives a new instance.

The generator warns about a value that breaks a pattern, a list, an interval, a date format or its XML Schema type, and
about a `_type` that is not allowed at that place. Nodes beyond what the archetype or a container allows are left out
with a warning, and every key of the data file the generator did not use is reported with its path. The instance still
has to pass both steps of the check.

`generate-instance.cmd` builds `instance-valid-generated-lead-exposure.xml` from `lead-exposure-case.json`, which holds
the data of the published instance `...v3EN.xml`. The generated instance has the same nodes and the same values of the
case. It differs in the identifiers and names of the record components, in the language of some texts, which in the
generated instance follows the script of the text, in the coding scheme of seven coded values without information (null
flavor NI) in four nodes, which the published instance leaves out, and in attributes the data file does not give, such
as the synthesised and uncertainty_expressed flags and the character set of one text. It is valid in both steps.

## Validity check

Step 1 checks the instances against the XML schemas of the RM and its data types. The script also rejects an instance
whose root element is in a namespace the schemas do not describe, because for such an element the .NET XML schema
validator it uses gives only a warning. Step 2 first checks the nodes of an instance: each must have a code from the
archetype, sit where the archetype places it, be of the right class, occur as many times as allowed and have the
attributes the archetype requires. When a coded attribute of the node itself, such as the structure type of a cluster,
has a code, the code and any coding scheme given must be ones the archetype allows. Then it checks the values: the
regular expressions and lists of allowed values, the language and character set of texts, the data type of each value,
the code and coding scheme of coded values, and the unit, its coding scheme and the allowed range of quantities and of
interval bounds. It does not check whether a code exists in its coding scheme, nor the ordered and unique properties of
containers. LinkEHR Studio 1.0.20240603 reports the archetype itself as valid.

## Negative probes

The two invalid instances and the 22 copies in `3-instances/negative-probes` are 24 negative probes, covering every kind
of constraint the script checks. Each is the third instance with one defect, which a comment at the top of the file
describes. The file name states the expected result, and in `negative-probes` also the defect. Five break the reference
model and fail step 1; the other 19 conform to it and fail step 2. The script rejects each probe in the expected step
and names the constraint it breaks, so `validate-all.cmd` reports 28 instances for this folder: 4 valid in both steps
and 24 invalid, all as expected.
