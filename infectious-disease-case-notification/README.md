# Infectious Disease Case Notification (EN ISO 13606)

`CEN-EN13606-COMPOSITION.InfectiousDiseaseCaseNotification.v1`

An EN ISO 13606 archetype of the rapid notification by which a physician reports a case of an infectious disease under
Ordinance No 21 of 18 July 2005 of the Bulgarian Ministry of Health, last amended in 2026. Built for the doctoral
thesis.

## Four sections

| Section | Holds |
| --- | --- |
| `SECTION-SUBJECT` | the subject of the notification: identifier, date of birth, sex |
| `SECTION-DISEASE` | the disease, by name, by ICD-10 code and by its number in Annex 1 of the ordinance, and optionally the date the person fell ill |
| `SECTION-CASE.CLASSIFICATION` | the case classification, the rule that produced it, and every criterion it rests on |
| `SECTION-REPORTER` | the reporting physician, the practice and the date |

The third section is what the model was built for. The class of a case - possible, probable or confirmed - is normally
set by a rule in the application logic, and its grounds can be read only in the system that computed it. Here it is
recorded in the document as a coded value, together with the grounds it rests on: each criterion with its category, its
number in Annex 3 of the ordinance, and its text.

## Terminology binding

For the content of the notification the archetype uses four coding schemes, all bound through `codingSchemeName` in the
data type itself rather than through a `term_binding` section: `ICD10_1998` for the ICD-10 code of the disease, and the
numbering of the ordinance's annexes - `NAREDBA21-PRIL1` for the number of the disease, `NAREDBA21-PRIL2` for the class
of the case and `NAREDBA21-PRIL3` for the criteria. The archetype has no binding to SNOMED CT or LOINC.

The name `ICD10_1998` is the one used in the published archetype of the occupational health assessment summary. The
ICD-10 codes are those the information system assigns to the diseases, and they include later additions by the WHO, such
as U07.1 for COVID-19.

**`CRITERION.CODE` and `CRITERION.CATEGORY` begin with the number of the disease in Annex 1.** Seven sub-items of Annex
1 have another number in Annex 3: 4.1 is section 4.5 there, 13.1 and 13.2 are 13.5 and 13.6, and 31.1, 36.1, 47.1 and
52.1 are 31.5, 36.5, 47.5 and 52.5. The codes of the criteria of these diseases therefore begin with the number of Annex
1, such as 13.1.1.1 for the criterion printed as 13.5.1.1. In section 14.1 (hepatitis A) the ordinance numbers the
laboratory and epidemiological criteria under 14.2.1 and 14.3.1, and `CRITERION.CODE` places them under 14.1.2.1 and
14.1.3.1. In the ordinance, 14.2.1 and 14.3.1 are also the numbers of the headings of the clinical criteria of hepatitis
B and C.

**One code can stand for two items.** Because of the numbers of Annex 1, a code of `NAREDBA21-PRIL3` can stand for an
item of a disease and for an item of its sub-item: 13.1.1 is a clinical criterion of disease 13 and the heading of the
clinical criteria of 13.1. Together with `DISEASE.CODE` the two are told apart.

**A criterion printed on the line of its category heading is numbered by the system.** Such a criterion, for example
"30.3. Epidemiological criteria: an epidemiological link...", has no number of its own in the ordinance, and
`CRITERION.CODE` is the number of the heading followed by .1 (30.3.1).

## Files

| File | Content |
| --- | --- |
| `1-reference-model/TS14796-dataTypes.xsd` | the EN ISO 13606 data types; see [NOTICE.md](../NOTICE.md) |
| `2-archetypes/CEN-EN13606-COMPOSITION.InfectiousDiseaseCaseNotification.v1.adl` | the archetype |
| `2-archetypes/CEN-EN13606-COMPOSITION.InfectiousDiseaseCaseNotification.v1.xsd` | the XML schema derived from it |
| `2-archetypes/LinkEHR-archetype-tree-2026-12-16.png` | the archetype as LinkEHR Studio renders it |
| `2-archetypes/LinkEHR-validation-2026-12-16.png` | the archetype validated in LinkEHR Studio 1.0.20240603: "The archetype is valid" |
| `3-instances/instance-valid.xml` | a valid instance, exported by the system |
| `3-instances/instance-valid-onset-date.xml` | the same notice with the date of onset added by hand, valid only under revision 1.1.0 |
| `3-instances/instance-invalid-structural-rm.xml` | the classification date written as 17.04.2026, which the date type of the RM does not accept |
| `3-instances/instance-invalid-semantic-archetype.xml` | the class of the case coded in `NAREDBA21-PRIL1` instead of `NAREDBA21-PRIL2` |
| `5-database-check/` | 3003 notices from the information system in a relational and in an XML database, with the queries that compare them; see below |

The schema is derived from the archetype: it describes the nodes of the archetype with their constraints and includes
the data types from `1-reference-model`. One check therefore covers both steps, and `4-validity-check` has only
`validate-all.cmd`. The attributes of the reference model classes, such as `name` and `rc_id`, are not in the schema.
Each invalid instance differs from the valid one by one value and a comment, and the schema rejects it with a single
error.

## Instance data

`instance-valid.xml` is a notification of a confirmed case of scarlet fever, as stored in the information system and
exported by it. **The data is generated**: the names, practices and identifiers are invented, and the personal
identification number (EGN) is not part of the document.

## Revision 1.1.0

The archetype is at revision 1.1.0, which adds the optional `ONSET.DATE` to `ENTRY-DISEASE`: the date the person fell
ill. The notification form in Annex 6 of the ordinance has this field, and the information system does not record it.
Existing instances stay valid, so the identifier keeps the version `v1`, and the revision is recorded in `other_details`
of the description, as CKM records the revision of its archetypes. All 3003 notices exported by the system are valid
against the new schema, and the five questions of the database check give the same answers. An instance with the date of
onset is not valid against the schema of the previous revision, which is in the history of this repository.

## Database check

[`5-database-check`](5-database-check) holds all 3003 notices of the information system twice: in its relational schema
and as instances of this archetype, exported by the system. All 3003 instances are valid against the schema derived from
the archetype. Five questions, each written in SQL and in XQuery, get the same answers from both databases. Performance
is not measured. See [`5-database-check/README.md`](5-database-check/README.md).

## Recorded as in the source

**A criterion may be unnumbered in the ordinance itself**, such as the clinical criterion of scarlet fever, the
laboratory criterion of section 31 and both criteria of section 59. `CRITERION.CODE` is therefore optional and such a
criterion carries only its category and its text, which is how the ordinance states it.

**In six sections the ordinance gives one number to two criteria, or to a criterion and a heading**: 17.2, 25, 30, 31.5,
41 and 43. In section 17.2 (influenza A(H5N1)), for example, the clinical criteria carry the numbers of the laboratory
criteria that follow them (17.2.2), and in section 41 (malaria) the clinical criterion carries the number of its heading
(41.1). `CRITERION.CODE` keeps these numbers, after the number of the disease in Annex 1, and the criteria are told
apart by their text.

**`APPLIED.RULE` is an uncoded string.** It is the expression the system used to compute the class, and there is no
nomenclature to bind it to.

**The ordinance names no code list for `SEX`**, and the database does not document the coding either, so the value is
recorded as the code the system uses, with no terminology named.

## Publication and scope

The archetype continues the work published in

> Simeon Abanos, Evgeniy Krastev, Petko Kovachev, Dimitar Tcharaktchiev, **Modeling and Clinical Data Exchange in
> Registration of Infectious Disease Cases**, *Annual of Sofia University "St. Kliment Ohridski", FMI*, vol. 110, 2023,
> pp. 7-23. DOI: [10.60063/GSU.FMI.110.7-23](https://doi.org/10.60063/GSU.FMI.110.7-23).

It follows the text of the ordinance as that text is held in the database of the information system.
