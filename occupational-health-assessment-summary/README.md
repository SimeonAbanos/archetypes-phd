# Occupational Health Assessment Summary (EN ISO 13606)

`CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v1`, in the file
`CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v3EN.adl`

The archetype, the three instances and the XML schemas of the reference model and its data types come from the
repository of Prof. Evgeniy Krastev,
[github.com/euggit/EN13606-archetypes](https://github.com/euggit/EN13606-archetypes). That repository accompanies

> Evgeniy Krastev, Dimitar Tcharaktchiev, Petko Kovachev, Simeon Abanos, **Occupational Health Assessment Summary
> Designed for Semantic Interoperability**, *International Journal of Medical Informatics*, vol. 178, 2023, Art.
> No. 105207. DOI: [10.1016/j.ijmedinf.2023.105207](https://doi.org/10.1016/j.ijmedinf.2023.105207). PMID: 37688835.

The files here refine the structure, naming and value constraints of the published version. The three instances are
valid in both steps, and the values of the case study are recorded with matching data types. The same updates are now
also in the original repository, whose history keeps the published version.

## Updates

The main changes concern the hierarchy of the nodes and the data types:

- `CHEMICAL_AGENTS` may repeat, one cluster per agent. It holds the CAS number of the agent as a coded value (CV) and
  its concentration in air as a physical quantity (PQ).
- `PERIODIC_MEDICAL_EXAMS` has a `BIOLOGICAL_MONITORING` cluster with the agent, the specimen, the result (PQ) and the
  reference range as an interval of physical quantities (IVLPQ).
- In the instances `...v3EN.xml` and `...v3EN_SAdata.xml`, each job is in its own employment section.
- In the instances, each diagnosis is a coded value (CV) with a code from a coding scheme the archetype allows. Where no
  diagnosis is recorded, the value has the null flavor NI (no information).
- The instances record the lead exposure case from the publication: lead (CAS number 7439-92-1) at 120 μg/m³ in air, 55
  μg/dL in blood with an upper limit of 25 μg/dL, and 0.25 μmol/L in urine with an upper limit of 0.10 μmol/L.
- As in the publication, the case is recorded in the periodic medical exams of the first job: the blood lead level in
  the fourth year of employment, and three months later the urine lead level, the diagnosis G62.2 and the conclusion of
  the occupational health service on the obligatory periodic exam. In `...v3EN.xml` and `...v3EN_SAdata.xml`, the
  periodic medical exams of the second job record no biological monitoring and no diagnosis.

The record component identifiers (`rc_id`) and the elements outside the case keep the placeholder values of the
generated instances: `oid_value` for identifiers, `originalText_value` for texts and generated dates.

## Files

| File | What it is |
| --- | --- |
| `1-reference-model/EN13606-RM.xsd`, `TS14796-dataTypes.xsd` | the XML schemas of the RM and of its data types; see [NOTICE.md](../NOTICE.md) |
| `2-archetypes/CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v3EN.adl` | the archetype |
| `3-instances/...v3EN.xml`, `...v3EN_SAdata.xml`, `instanceCOMPOSITION... - instance.xml` | the three published instances |
| `3-instances/instance-invalid-structural-rm.xml` | the third instance without `rc_id` |
| `3-instances/instance-invalid-semantic-archetype.xml` | the third instance with a Bulgarian personal identification number (EGN) of nine digits instead of ten |
| `3-instances/negative-probes/` | 20 more copies of the third instance, each with one defect |

## Validity check

Step 1 checks the instances against the XML schemas of the RM and its data types. Step 2 first checks the nodes of an
instance: each must have a code from the archetype, sit where the archetype places it, be of the right class, occur as
many times as allowed and have the attributes the archetype requires. Then it checks the values: the regular expressions
and lists of allowed values, the language and character set of texts, the data type of each value, the code and coding
scheme of coded values, and the unit, its coding scheme and the allowed range of quantities and of interval bounds. It
does not check whether a code exists in its coding scheme, nor the ordered and unique properties of containers. LinkEHR
Studio 1.0.20240603 reports the archetype itself as valid.

## Negative probes

The two invalid instances and the 20 copies in `3-instances/negative-probes` are 22 negative probes, covering every kind
of constraint the script checks. Each is the third instance with one defect. Each file name states the expected result,
and in `negative-probes` also the defect, which a comment at the top of the file describes. Four break the reference
model and fail step 1; the other 18 conform to it and fail step 2. The script rejects each probe in the expected step
and names the constraint it breaks, so `validate-all.cmd` reports 25 instances for this folder: 3 valid in both steps
and 22 invalid, all as expected.
