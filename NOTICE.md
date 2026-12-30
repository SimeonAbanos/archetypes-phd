# Third-party material

The author's own work is released under CC0 1.0 Universal; see [LICENSE](LICENSE). The files below are not, or not only,
the work of the author. All of them are included unchanged unless stated otherwise.

## Schemas of the EN ISO 13606 reference model

`EN13606-RM.xsd` and `TS14796-dataTypes.xsd` are the work of

> IBIME, Grupo de Informática Biomédica, Instituto ITACA, Universidad Politécnica de Valencia, Spain

and are distributed under the Creative Commons Attribution (CC-BY) licence. They are tools used here, not artefacts of
this work, and the CC0 dedication does not extend to them. They come from the "ISO 13606:2008 XML Schema" package
(v20150312) at en13606.org. As in the published repository of the occupational health assessment summary, their target
namespace is `http://EN13606-RM.xsd` instead of `CEN/13606/RM`.

## Occupational health assessment summary

The archetype and the three published instances in
[`occupational-health-assessment-summary`](occupational-health-assessment-summary) come from
[github.com/euggit/EN13606-archetypes](https://github.com/euggit/EN13606-archetypes) by Prof. Evgeniy Krastev and
Simeon Abanos, released under CC0 1.0 Universal. They are included with the updates listed in the README of that
folder. The invalid instances, including the negative probes in `3-instances/negative-probes`, are derived from them.
So are the data of the lead exposure case in `3-instances/generation` and the instance generated from these data.

## Ambulatory list

The archetype in [`ambulatory-list`](ambulatory-list) is rebuilt from `CEN-EN13606-COMPOSITION.PATIENT.v1` by Prof.
Evgeniy Krastev (FMI, Sofia University St. Kliment Ohridski, 2019), which is not part of this repository. The names and
codes of its elements, and the kind of value each holds, come from that archetype.

## openEHR archetypes

`openEHR-EHR-OBSERVATION.body_weight.v2`, `openEHR-EHR-OBSERVATION.height.v2` and
`openEHR-EHR-OBSERVATION.body_mass_index.v2` in [`body-mass-index`](body-mass-index) are published by the openEHR
Foundation in the Clinical Knowledge Manager under the Creative Commons Attribution-ShareAlike 4.0 International
licence. The operational template `anthropometric_measurements.en.v0.opt` contains them, and their licence applies to
that part of it. The same holds for `anthropometric_measurements.en.v0.xsd`, the TDS derived from the operational
template, which takes the names of its elements from them.

## Schema of the openEHR reference model

`body-mass-index/1-reference-model/Version.xsd` comes from EHRServer by CaboLabs, tag v2.3
([github.com/ppazos/cabolabs-ehrserver](https://github.com/ppazos/cabolabs-ehrserver)), under the Apache License 2.0,
whose text is in `body-mass-index/1-reference-model/LICENSE-Apache-2.0.txt`.
