@echo off
rem Generation of the instance of the lead exposure case from the archetype, the XML schema of the
rem reference model and the data in lead-exposure-case.json, into
rem ..\instance-valid-generated-lead-exposure.xml. Check it with ..\..\4-validity-check\validate-all.cmd.
rem Runs generate-instance.ps1 from this folder. The window stays open until a key is pressed.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0generate-instance.ps1" -Archetype "%~dp0..\..\2-archetypes\CEN-EN13606-COMPOSITION.OccupationalHealthAssessmentSummary.v3EN.adl" -Schema "%~dp0..\..\1-reference-model\EN13606-RM.xsd" -Data "%~dp0lead-exposure-case.json" -Out "%~dp0..\instance-valid-generated-lead-exposure.xml"
pause
