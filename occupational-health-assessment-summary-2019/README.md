# Occupational Health Assessment Summary (EN ISO 13606:2019, ADL 2)

`ISO-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v1.0.0`, in the file
`2-archetypes/ISO-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v1.0.0.adls`

This set converts the archetype of the occupational health assessment summary and its instances from the reference model
of the first edition of EN ISO 13606 (2008) to that of the second edition (2019), and the archetype from ADL 1.4 to
ADL 2. The first-edition set is in
[`occupational-health-assessment-summary`](../occupational-health-assessment-summary); the conversion does not change
it. The archetype of this set is derived from `CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v1`, the
first-edition archetype by Evgeniy Krastev and Simeon Abanos (2022). Simeon Abanos, the author of this set, made the
conversion, the validity check and the negative probes for his doctoral thesis "Archetype-Oriented Modeling and
Management of Clinical Data". The differences between the two editions, and what the conversion loses, are described in
Bulgarian in [Разлики между първото и второто издание.txt](Разлики%20между%20първото%20и%20второто%20издание.txt).

## Files

| File | Content |
| --- | --- |
| `1-reference-model/ISO13606-2018-RM.xsd` | the XML schema of the reference model (RM) of EN ISO 13606-1:2019, as of its final draft (FDIS); see [NOTICE.md](../NOTICE.md) |
| `1-reference-model/iso_EN13606_2019.0.0.bmm` | the same RM as a schema in openEHR's Basic Meta-Model (BMM), the form in which ADL Workbench and Archie read a reference model |
| `1-reference-model/iso13606_2019_aom_profile.arp` | the AOM profile of this RM, which maps the types of the Archetype Object Model (AOM) to those of the RM |
| `2-archetypes/...v1.0.0.adls` | the archetype in ADL 2 |
| `2-archetypes/...v1.0.0.opt2.json` | its operational template in JSON, which step 2 of the check reads |
| `3-instances/instance-valid-converted-*.xml` | the four valid instances of the first-edition set, converted to the 2019 schema |
| `3-instances/negative-probes/` | 24 copies of the converted third instance, each with one defect |
| `4-validity-check/` | the two-step validity check: `validate.ps1` and the three `.cmd` files that run it |
| `conversion/` | the scripts that built the set, the first-edition archetype in ADL 2 (the intermediate result) and a variant of the archetype for ADL Workbench |

## Reference model

The XML schema comes from en13606.org, in the package ISO13606-2018-XMLSchema-v20180425. Its version, 20171110-FDIS, is
that of the final draft of the standard. Checked against the published text of EN ISO 13606-1:2019, the schema has the
classes and attributes this set uses. Where the two differ, the instances follow the schema. The schema names the
attribute of CODED_SIMPLE `value`, where the standard has `code`. It writes the attributes of AUDIT_INFO in snake case
(`audit_event_id` and so on), where the standard writes `auditEventId` and so on. It types `code_system` as a string,
where the standard has a UID. It also makes ITEM a subclass of STRUCTURE_COMPONENT, so ELEMENT inherits links and
attestations, while in the standard ELEMENT is a leaf without them. openEHR's reference-models repository has BMM
schemas for EN ISO 13606 only for the 2008 edition, so `conversion/xsd2bmm_13606_2019.py` generates the BMM schema of
this set from the XML schema, class by class.

## Conversion

ADL Workbench 2.1.0.3251 converted the archetype from ADL 1.4 to ADL 2 with the BMM schemas of the 2008 edition from
openEHR's reference-models repository. `fix2008_adl2.py` and `restore_from_adl14.py` repair the result and put back what
ADL Workbench drops or changes. `adl2_2008_to_2019.py` then applies the differences between the two schemas. The
reference range, an interval of quantities in the first edition, becomes a cluster of two elements,
`REFERENCE_RANGE_LOW` (`id629`) and `REFERENCE_RANGE_HIGH` (`id630`). ADL Workbench does not accept constraints inside a
node of the class DATE, so `awb_compat_dates.py` writes a variant for it without the 12 date patterns; the archetype in
`2-archetypes` keeps them.

`convert_instance_2008_to_2019.py` converts an instance: it puts the composition into an EHR extract, rewrites each
value in the 2019 data types and maps each node code atN to idN+1, checking that the archetype has that node with the
same class. An element of the source that no rule covers stops the run. Every record component of the four instances is
kept, and so is every value for which the 2019 schema has a place. What the schema has no place for is dropped: the
names of the nodes (including names an instance gives its own nodes, such as "Employment data (Job 1)"), the flags
`synthesised` and `uncertainty_expressed`, the structure types of clusters and the item category, the character sets of
texts, the code systems of languages and units, which the 2019 edition implies (IETF RFC 3066 for languages, UCUM for
units) instead of recording them, and whether the bounds of the reference range are closed. The values with the null
flavor NI are dropped as well, and their elements are left without a value. The committer, the time and the system of
the committal in the source become the audit record of the composition (AUDIT_INFO), of which the 2019 edition requires
at least one. Its event is "Patient Record" (110110) of the DICOM terminology (1.2.840.10008.2.16.4), with the action C
(create). Leading and trailing white space is removed from texts, and each inner run of white space becomes a single
space. The XML comments between the nodes, most of which name a node, are kept, except the one before a dropped value.

In the composition and its record components, `archetype_id` holds the archetype as its root and the node code as its
extension. The extract has no archetype, but the 2019 schema requires an `archetype_id`, an `rc_id` and an `ehr_id` for
it, and an `rc_id` for each new bound element. The standard also requires a subject of care (`subject_of_care`) for the
extract and gives `rm_id` the value `ISO 13606`. Each new identifier, and each identifier that replaces the placeholder
`oid_value` of the source (in an `rc_id`, the EHR system or the committer), where the 2019 edition requires a UID, is an
OID under 2.25. It is derived from a version 5 UUID of a seed and the role of the identifier; for an `rc_id` the role
includes the place of the component. The seed is the `rc_id` of the composition in the source or, when that is the
placeholder, the name of the source file prefixed with `oid_value:`. The same source therefore always gives the same
instance. As the standard requires a UID for a code system (7.2.6), each code system is named by its OID in the HL7
registry, and the archetype constrains the same OIDs. These are CAS 2.16.840.1.113883.6.61, ICD-10
2.16.840.1.113883.6.3, ICD-10 American English 2.16.840.1.113883.6.3.1 and SNOMED CT 2.16.840.1.113883.6.96. These OIDs
do not name a version of the code system, although the standard expects the UID to identify the exact version.

## Validity check

Step 1 checks every instance against the XML schema of the RM. Step 2 checks it against the operational template, which
`conversion/ArchieCheck.java` writes from the archetype with Archie 4.1.0: every node must be one the archetype defines
in that place, of its class or a subclass of it and as many times as allowed; the attributes the archetype requires must
be there, and the containers must hold as many members as allowed; every value must be of a data type allowed there, and
every text, code, code system, unit, number and date must match its pattern, list or interval. Patterns are matched as
in Java: `\d` and `\s` stand for ASCII digits and white space, and `.` does not match a line break. An absent container
counts as an empty one, since XML cannot tell the two apart. An optional single value, such as the value of an element,
is checked only when present. In the first-edition archetype the value of most elements may be absent (existence 0..1);
the ADL 2 form leaves this to the reference model, where the value is optional, and ADL 2 (section 4.3.4.2) defines the
occurrences of the object of a single-valued attribute by the existence of the attribute. The check therefore lets an
element without a value pass even where the object under its value has occurrences {1}, a case ADL 2 does not address;
the four converted instances have such elements. Archie applies a stricter reading to openEHR data and would require
these values. The check does not cover whether a code exists in its code system, nor whether containers are ordered or
unique. Nor does it cover the rules of the standard that the XML schema does not express, such as the subject of care of
the extract and the audit record of the composition. Archie 4.1.0 reports the archetype itself as valid against AOM 2
and the BMM schema of this set, and ADL Workbench 2.1.0.3251 does so for the variant without date patterns.

## Negative probes

`conversion/negative_probes_2019.py` builds the 24 probes in `3-instances/negative-probes`, each with one defect, which
a comment before the root element describes. Six break the XML schema and fail step 1, among them a text and a namespace
in their first-edition form. The other 18 conform to the schema and fail step 2. Each file name states the expected
result. `validate-all.cmd` reports 28 instances: 4 valid in both steps and 24 invalid, all as expected, in Windows
PowerShell 5.1 and in PowerShell 7.
