# Ambulatory List (EN ISO 13606)

`CEN-EN13606-COMPOSITION.AmbulatoryList.v1`

An EN ISO 13606 archetype of the ambulatory list, the record of a single visit that a Bulgarian general practitioner
reports to the National Health Insurance Fund. It has four sections, one for each stage of the visit: observation,
evaluation, instruction and action (`SECTION-OBSERVATION`, `SECTION-EVALUATION`, `SECTION-INSTRUCTION` and
`SECTION-ACTION`). Rebuilt for the doctoral thesis from a 2019 archetype.

## Origin

The archetype follows the method published in sections 5 and 6 of

> Evgeniy Krastev, Dimitar Tcharaktchiev, Kalinka Kaloyanova, Lyubomir Kirov, Petko Kovachev, Simeon Abanos, Nonka
> Mateva, **Standards Based Adaptation of Clinical Documents for Interoperability of e-Health Services**, *Information
> Systems and Grid Technologies* (ISGT 2020), Sofia, Bulgaria (online), 29-30 May 2020, pp. 14-29.
> (CEUR-WS.org vol. 2656).

It takes the names and codes of its elements, and the kind of value each holds, from
`CEN-EN13606-COMPOSITION.PATIENT.v1` (E. Krastev, FMI, 2019), from which it was rebuilt. That archetype is not part of
this repository. Where the method maps data types to ISO 21090, this archetype uses the CEN/TS 14796 data types of
`TS14796-dataTypes.xsd`, like the other first-edition EN ISO 13606 archetypes here.

## Differences from the source archetype

Three differences follow the publication: the identifier, the four sections as direct parts of the composition, and the
binding of the diagnoses to `ICD10_1998`. Four further changes are made here. The 18 nodes of the coded attributes, such
as `structure_type`, have terms in the ontology. The clusters `SIMP.CONSULT`, `VSD.SIMP.CONSULT` and `HOSP` and the
`MKBLinkD` of `ENTRY-DIAG` may hold several elements, where their `parts` allowed at most one. The item category of both
`MKBLinkD` clusters is IC02, supplementary details, instead of IC07, a reference to a knowledge source. The list of item
categories is named `CEN/TC251/EN13606-3:ITEM_CATEGORY`, like the other lists of EN ISO 13606-3 and as in the
first-edition archetype of the occupational health assessment summary. The other constraints of `PATIENT.v1` are kept as
they are. The four changes are recorded in `other_details` of the archetype, which is in the Draft state and keeps the
identifier v1.

## Files

| File | Content |
| --- | --- |
| `1-reference-model/TS14796-dataTypes.xsd` | the EN ISO 13606 data types; see [NOTICE.md](../NOTICE.md) |
| `2-archetypes/CEN-EN13606-COMPOSITION.AmbulatoryList.v1.adl` | the archetype |
| `2-archetypes/CEN-EN13606-COMPOSITION.AmbulatoryList.v1.xsd` | the XML schema derived from it |
| `3-instances/instance-valid.xml` | a minimal valid instance |
| `3-instances/instance-invalid-structural-rm.xml` | the code of the diagnosis placed before its coding scheme, contrary to the order in the schema of the data types |
| `3-instances/instance-invalid-semantic-archetype.xml` | the diagnosis coded in `SNOMED-CT`, whereas the archetype requires `ICD10_1998` |

The schema is derived from the archetype: it describes the nodes of the archetype and the coding scheme of the
diagnoses, and includes the data types from `1-reference-model`. One check therefore covers both steps, and
`4-validity-check` has only `validate-all.cmd`. The schema does not describe the attributes of the reference model
classes, such as `structure_type` and `item_category`, nor the other constraints on values in the archetype, such as the
single allowed value 1 of `DAY` and `CountP` and the languages of `ImeMD`.

The instances are deliberately minimal: one section with one entry, holding a diagnosis with its ICD-10 code and no data
about any person. They show that the derived schema accepts and rejects instances as intended.
