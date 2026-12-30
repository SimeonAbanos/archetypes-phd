# Generation of an EN ISO 13606 instance from an archetype in ADL 1.4 as LinkEHR Studio writes it
# (explicit occurrences and existence, one constraint per line, no slots or internal references).
#   powershell -File generate-instance.ps1 -Archetype <archetype.adl> -Schema <reference model.xsd>
#              -Out <instance.xml> [-Data <case.json>] [-Language en] [-AllNodes]
# The archetype gives the nodes of the instance, their classes, codes and number of occurrences,
# and the constraints on the values. The XML schema of the reference model gives the order of the
# elements and what every record component and data value must contain (its name, identifier,
# committal and so on). The data file gives the values of a case, nested along the tree of the
# archetype and keyed by the codes of the nodes; a node without data is written only when the
# archetype requires it, with a value the archetype allows, or with every node the archetype
# allows once when -AllNodes is given. Keys of the data file that are not used are reported.
# -Language selects the language of the names of the nodes (by default the original language of
# the archetype). The branch for the schema of the 2019 edition (root EHR_EXTRACT, values in XML
# attributes) has been tried with a test archetype only.
# The instance still has to pass the two-step check of the set (validate-all.cmd).
param(
    [Parameter(Mandatory = $true)][string]$Archetype,
    [Parameter(Mandatory = $true)][string]$Schema,
    [Parameter(Mandatory = $true)][string]$Out,
    [string]$Data = '',
    [string]$Language = '',
    [switch]$AllNodes
)

$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$xsiNs = 'http://www.w3.org/2001/XMLSchema-instance'
$script:sha = [System.Security.Cryptography.SHA1]::Create()
# the concrete class written where the schema names an abstract one and nothing else decides
$script:concrete = @{ TEXT = 'SIMPLE_TEXT'; DATA_VALUE = 'SIMPLE_TEXT'; QUANTITY = 'PQ'; CONTENT = 'SECTION'; ITEM = 'ELEMENT'; RECORD_COMPONENT = 'COMPOSITION' }
$script:warnings = New-Object System.Collections.ArrayList
$script:oidCount = 0
$script:usedProps = New-Object System.Collections.Generic.HashSet[object]
$script:textHint = $null

# ---------------------------------------------------------------- the XML schema

$set = New-Object System.Xml.Schema.XmlSchemaSet
$set.XmlResolver = New-Object System.Xml.XmlUrlResolver
$rd = [System.Xml.XmlReader]::Create((Resolve-Path -LiteralPath $Schema).ProviderPath)
$main = [System.Xml.Schema.XmlSchema]::Read($rd, $null)
$rd.Close()
[void]$set.Add($main)
$set.Compile()
# the namespace of the instance is the target namespace of the schema (none for some schemas)
$script:ns = $(if ($null -ne $main.TargetNamespace) { $main.TargetNamespace } else { '' })
$script:types = @{}
foreach ($t in $set.GlobalTypes.Values) { if ($t.QualifiedName.Namespace -eq $script:ns) { $script:types[$t.QualifiedName.Name] = $t } }
$script:parts = @{}

function Add-Particle($list, $p) {
    if ($p -is [System.Xml.Schema.XmlSchemaSequence]) { foreach ($i in $p.Items) { Add-Particle $list $i } }
    elseif ($p -is [System.Xml.Schema.XmlSchemaElement]) {
        $st = $p.ElementSchemaType
        [void]$list.Add((New-Object PSObject -Property @{
            Name = $p.QualifiedName.Name; Type = $st.QualifiedName.Name
            Simple = ($st -is [System.Xml.Schema.XmlSchemaSimpleType]); Base = (Get-SimpleBase $st); Attr = $false
            Min = [int]$p.MinOccurs; Many = ($p.MaxOccurs -gt 1); Fixed = $p.FixedValue }))
    }
}

# xs:boolean, xs:integer, xs:double, xs:date, xs:dateTime or xs:string behind a simple type
function Get-SimpleBase($st) {
    if ($st -isnot [System.Xml.Schema.XmlSchemaSimpleType]) { return '' }
    $c = $st
    while ($null -ne $c -and $c.QualifiedName.Namespace -ne 'http://www.w3.org/2001/XMLSchema') { $c = $c.BaseXmlSchemaType }
    if ($null -ne $c -and $c.QualifiedName.Name -ne 'anySimpleType') { return $c.QualifiedName.Name }
    # a union such as dateTime-time
    if ($st.Content -is [System.Xml.Schema.XmlSchemaSimpleTypeUnion]) { return $st.Content.BaseMemberTypes[0].QualifiedName.Name }
    return 'string'
}

# The XML attributes of a type, then its elements in the order of the schema, those of its base
# types first. The schema of the first edition carries every value in an element, the schema of
# the second edition carries the plain values in attributes.
function Get-Particles([string]$type) {
    if (-not $script:parts.ContainsKey($type)) {
        $list = New-Object System.Collections.ArrayList
        $t = $script:types[$type]
        if ($t -is [System.Xml.Schema.XmlSchemaComplexType]) {
            foreach ($a in $t.AttributeUses.Values) {
                [void]$list.Add((New-Object PSObject -Property @{
                    Name = $a.QualifiedName.Name; Type = $a.AttributeSchemaType.QualifiedName.Name; Simple = $true; Attr = $true
                    Base = (Get-SimpleBase $a.AttributeSchemaType); Min = $(if ($a.Use -eq [System.Xml.Schema.XmlSchemaUse]::Required) { 1 } else { 0 })
                    Many = $false; Fixed = $a.FixedValue }))
            }
            if ($null -ne $t.ContentTypeParticle) { Add-Particle $list $t.ContentTypeParticle }
        }
        $script:parts[$type] = $list
    }
    return , $script:parts[$type]
}

function Test-Abstract([string]$type) { return ($script:types.ContainsKey($type) -and $script:types[$type].IsAbstract) }

function Test-Derived([string]$type, [string]$base) {
    $t = $script:types[$type]
    while ($null -ne $t) { if ($t.QualifiedName.Name -eq $base) { return $true }; $t = $t.BaseXmlSchemaType }
    return $false
}

# ---------------------------------------------------------------- the archetype

$lines = [System.IO.File]::ReadAllLines((Resolve-Path -LiteralPath $Archetype).ProviderPath, [System.Text.Encoding]::UTF8)

function Read-Tree($lines) {
    $root = $null
    $stack = New-Object System.Collections.ArrayList
    $i = 0
    while ($i -lt $lines.Length -and $lines[$i] -notmatch '^definition\s*$') { $i++ }
    for ($i++; $i -lt $lines.Length; $i++) {
        $l = $lines[$i]
        if ($l -match '^(ontology|invariant)\b') { break }
        $o = [regex]::Match($l, '^\s*([A-Z_]+)\[(at\d+(?:\.\d+)*)\]\s+occurrences matches \{(\d+)\.\.(\d+|\*)\}\s+matches \{(.*)$')
        if ($o.Success) {
            $obj = New-Object PSObject -Property @{ Class = $o.Groups[1].Value; Code = $o.Groups[2].Value
                Min = [int]$o.Groups[3].Value; Max = $(if ($o.Groups[4].Value -eq '*') { [int]::MaxValue } else { [int]$o.Groups[4].Value })
                Attrs = (New-Object System.Collections.ArrayList) }
            if ($stack.Count -gt 0) { [void]$stack[$stack.Count - 1].Children.Add($obj) } else { $root = $obj }
            if (($o.Groups[5].Value -replace '--.*$', '').Trim() -eq '') { [void]$stack.Add($obj) }
            continue
        }
        $a = [regex]::Match($l, '^\s*([A-Za-z_]+) existence matches \{(\d+)\.\.(\d+)\}(?: cardinality matches \{(\d+)\.\.(\d+|\*)[^}]*\})? matches \{(.*)$')
        if ($a.Success -and $stack.Count -gt 0) {
            $multi = $a.Groups[4].Success
            $rest = $a.Groups[6].Value.Trim()
            $att = New-Object PSObject -Property @{ Name = $a.Groups[1].Value; Min = [int]$a.Groups[2].Value; Multiple = $multi
                CMin = $(if ($multi) { [int]$a.Groups[4].Value } else { 0 })
                CMax = $(if (-not $multi) { 1 } elseif ($a.Groups[5].Value -eq '*') { [int]::MaxValue } else { [int]$a.Groups[5].Value })
                Primitive = $(if ($rest -ne '') { $rest.Substring(0, $rest.Length - 1).Trim() } else { $null })
                Children = (New-Object System.Collections.ArrayList) }
            [void]$stack[$stack.Count - 1].Attrs.Add($att)
            if ($rest -eq '') { [void]$stack.Add($att) }
            continue
        }
        if ($l -match '^\s*\}\s*(--.*)?$' -and $stack.Count -gt 0) { $stack.RemoveAt($stack.Count - 1) }
    }
    return $root
}

# The texts of the nodes in one language of the ontology: at-code -> text.
function Read-Terms($lines, [string]$lang) {
    $text = [string]::Join("`n", $lines)
    $s = $text.IndexOf('term_definitions')
    $terms = @{}
    if ($s -lt 0) { return $terms }
    $e = $text.IndexOf('constraint_definitions', $s); if ($e -lt 0) { $e = $text.IndexOf('term_binding', $s) }; if ($e -lt 0) { $e = $text.Length }
    $block = $text.Substring($s, $e - $s)
    $langs = [regex]::Matches($block, '\["([A-Za-z-]+)"\]\s*=\s*<\s*items\s*=\s*<')
    for ($k = 0; $k -lt $langs.Count; $k++) {
        if ($langs[$k].Groups[1].Value -ne $lang) { continue }
        $end = $(if ($k + 1 -lt $langs.Count) { $langs[$k + 1].Index } else { $block.Length })
        $part = $block.Substring($langs[$k].Index, $end - $langs[$k].Index)
        foreach ($m in [regex]::Matches($part, '\["(at\d+(?:\.\d+)*)"\]\s*=\s*<\s*text\s*=\s*<"((?:[^"\\]|\\.)*)">')) { $terms[$m.Groups[1].Value] = $m.Groups[2].Value }
        break
    }
    return $terms
}

$tree = Read-Tree $lines
$script:archetypeId = ''
foreach ($l in $lines) { $m = [regex]::Match($l, '^\s*((?:openEHR|CEN|ISO)-[A-Za-z0-9]+-[A-Z_]+\.[A-Za-z0-9_-]+\.v\d+)\s*$'); if ($m.Success) { $script:archetypeId = $m.Groups[1].Value; break } }
if ($null -eq $tree) { throw 'The archetype has no definition section.' }
$m = [regex]::Match([string]::Join("`n", $lines), 'original_language\s*=\s*<\[ISO_639-1::([A-Za-z-]+)\]>')
$origLanguage = $(if ($m.Success) { $m.Groups[1].Value } else { 'en' })
if ($Language -eq '') { $Language = $origLanguage }
$script:terms = Read-Terms $lines $Language
if ($script:terms.Count -eq 0 -and $Language -ne $origLanguage) {
    [void]$script:warnings.Add('the archetype has no names in the language ' + $Language + '; the original language ' + $origLanguage + ' is used')
    $script:terms = Read-Terms $lines $origLanguage
}

# ---------------------------------------------------------------- the data

# A property of an object of the data file; every property read is noted as used.
function Get-Prop($o, [string]$name) {
    if ($null -eq $o -or $o -isnot [System.Management.Automation.PSCustomObject]) { return $null }
    $p = $o.PSObject.Properties[$name]
    if ($null -eq $p) { return $null }
    [void]$script:usedProps.Add($p)
    return , $p.Value
}
function Test-Prop($o, [string]$name) { return ($null -ne $o -and $o -is [System.Management.Automation.PSCustomObject] -and $null -ne $o.PSObject.Properties[$name]) }
# A property read without noting it as used (to compare alternatives).
function Read-Prop($o, [string]$name) { if (Test-Prop $o $name) { return , $o.PSObject.Properties[$name].Value }; return $null }
# Notes a whole part of the data as used (a node that is left out is reported once, not key by key).
function Set-Used($o) {
    if ($o -is [System.Management.Automation.PSCustomObject]) { foreach ($p in $o.PSObject.Properties) { [void]$script:usedProps.Add($p); Set-Used $p.Value } }
    elseif ($o -is [System.Array]) { foreach ($x in $o) { Set-Used $x } }
}


# The time of the case as a clock time, without its offset, so that the dates derived from it do not
# depend on the time zone of the computer; the time of the composition stays as written. PowerShell 7
# reads an ISO date-time in JSON as a DateTime.
function Get-CaseTime($case) {
    $t = Get-Prop $case 'time'
    if ($null -eq $t -or [string]$t -eq '') { return $null }
    if ($t -is [datetime]) { return $t }
    $dto = [DateTimeOffset]::MinValue
    if (-not [DateTimeOffset]::TryParse([string]$t, $inv, [Globalization.DateTimeStyles]::None, [ref]$dto)) {
        throw ('The time of the case "' + [string]$t + '" is not a valid date and time (yyyy-MM-ddTHH:mm:ss).')
    }
    return $dto.DateTime
}

$script:case = $null
$now = Get-Date
$script:timeDt = New-Object DateTime ($now.Year, $now.Month, $now.Day, $now.Hour, $now.Minute, $now.Second)
$script:time = $script:timeDt.ToString('yyyy-MM-ddTHH:mm:ss', $inv)
$script:dataHash = ''
if ($Data -ne '') {
    $json = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Data).ProviderPath, [System.Text.Encoding]::UTF8)
    try { $script:case = $json | ConvertFrom-Json }
    catch { throw ('The data file is not valid JSON for PowerShell (keys that differ only in letter case are not allowed): ' + $_.Exception.Message) }
    $script:dataHash = [BitConverter]::ToString($script:sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($json))).Replace('-', '')
    $t0 = Get-CaseTime $script:case
    if ($null -ne $t0) {
        $script:timeDt = $t0
        $tx = [string](Get-Prop $script:case 'time')
        $script:time = $(if ($tx -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?(Z|[+-]\d\d:\d\d)?$') { $tx } else { $t0.ToString('yyyy-MM-ddTHH:mm:ss', $inv) })
    }
    $ca = Get-Prop $script:case 'archetype'
    if ($null -ne $ca -and [string]$ca -ne '' -and [string]$ca -ne $script:archetypeId) {
        [void]$script:warnings.Add('the data file is for ' + [string]$ca + ', the archetype is ' + $script:archetypeId)
    }
    [void](Get-Prop $script:case 'description')
}


# ---------------------------------------------------------------- values from the constraints

# The strings of a list such as "a","b"; "b" - after ";" stands the assumed value.
function Get-Strings([string]$spec) { return @([regex]::Matches(($spec -split ';', 2)[0], '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value }) }

function Get-Assumed([string]$spec) {
    $p = $spec -split ';', 2
    if ($p.Count -lt 2) { return $null }
    $a = $p[1].Trim()
    if ($a.StartsWith('"')) { $m = [regex]::Match($a, '"([^"]*)"'); return $m.Groups[1].Value }
    return $a
}

# A string that the regular expression accepts: a few plain candidates, then one built from the pattern.
function Get-Sample([string]$rx) {
    $r = New-Object System.Text.RegularExpressions.Regex('\A(?:' + $rx + ')\z')
    foreach ($c in @('text', 'Text', 'A', 'a', '1', '0', '00', '000', '0000000000', 'A1', 'x')) { if ($r.IsMatch($c)) { return $c } }
    $s = [regex]::Replace($rx, '\\d\{(\d+)\}', [System.Text.RegularExpressions.MatchEvaluator]{ param($m) '0' * [int]$m.Groups[1].Value })
    $s = $s -replace '\\d', '0' -replace '\[[^\]]*\]\+?', 'a' -replace '[\^\$\(\)\*\?\|]', ''
    if ($r.IsMatch($s)) { return $s }
    return $null
}

# The bounds of an interval such as |0.0..100.0|, |>=0.0|, |<5| or |>-1..<10|: each bound is
# @(number, inclusive, text) or $null.
function Read-Interval([string]$spec) {
    $c = ($spec -split ';', 2)[0].Trim().Trim('|').Trim()
    $parts = @($c -split '\.\.')
    $low = $null; $high = $null
    if ($parts.Count -eq 2) {
        $m = [regex]::Match($parts[0].Trim(), '^(>=|>)?\s*(-?[\d.]+)$'); if ($m.Success) { $low = @([double]::Parse($m.Groups[2].Value, $inv), ($m.Groups[1].Value -ne '>'), $m.Groups[2].Value) }
        $m = [regex]::Match($parts[1].Trim(), '^(<=|<)?\s*(-?[\d.]+)$'); if ($m.Success) { $high = @([double]::Parse($m.Groups[2].Value, $inv), ($m.Groups[1].Value -ne '<'), $m.Groups[2].Value) }
        return @{ Low = $low; High = $high; Ok = ($null -ne $low -or $null -ne $high) }
    }
    $m = [regex]::Match($c, '^(>=|<=|>|<)?\s*(-?[\d.]+)$')
    if (-not $m.Success) { return @{ Low = $null; High = $null; Ok = $false } }
    $b = @([double]::Parse($m.Groups[2].Value, $inv), $true, $m.Groups[2].Value)
    switch ($m.Groups[1].Value) {
        '>=' { $low = $b } '>' { $b[1] = $false; $low = $b }
        '<=' { $high = $b } '<' { $b[1] = $false; $high = $b }
        default { $low = $b; $high = $b }
    }
    return @{ Low = $low; High = $high; Ok = $true }
}

# A number inside an interval, or the assumed value after ";": an inclusive lower bound, else an
# inclusive upper bound without a lower one, else the middle of the two bounds, else one step
# inside the single bound. For an integer type the number is a whole number inside the interval.
function Get-Number([string]$spec, [string]$base) {
    $as = Get-Assumed $spec
    if ($null -ne $as -and $as -match '^-?\d') { return $as }
    $r = Read-Interval $spec
    if (-not $r.Ok) { return $null }
    $l = $r.Low; $h = $r.High
    if (@('integer', 'int', 'long', 'short', 'nonNegativeInteger', 'positiveInteger') -contains $base) {
        if ($null -ne $l) { $x = $(if ($l[1]) { [Math]::Ceiling($l[0]) } else { [Math]::Floor($l[0]) + 1 }) }
        else { $x = $(if ($h[1]) { [Math]::Floor($h[0]) } else { [Math]::Ceiling($h[0]) - 1 }) }
        return ([long]$x).ToString($inv)
    }
    if ($null -ne $l -and $l[1]) { return $l[2] }
    if ($null -eq $l -and $h[1]) { return $h[2] }
    if ($null -ne $l -and $null -ne $h) { $x = ($l[0] + $h[0]) / 2 }
    elseif ($null -ne $l) { $x = $l[0] + 1 }
    else { $x = $h[0] - 1 }
    return ([double]$x).ToString('R', $inv)
}

# A date or time in the form of an ISO 8601 pattern such as yyyy-mm-dd or yyyy-mm-ddThh:mm:ss.
function Get-DateValue([string]$pattern, [string]$base) {
    $t = $script:timeDt
    if ($pattern -match 'T|hh') { return $t.ToString('yyyy-MM-ddTHH:mm:ss', $inv) }
    if ($base -eq 'dateTime') { return $t.ToString('yyyy-MM-ddTHH:mm:ss', $inv) }
    return $t.ToString('yyyy-MM-dd', $inv)
}

# The value of a primitive constraint the archetype allows, or $null if it cannot be derived.
function Get-Default([string]$spec, [string]$base) {
    $s = $spec.Trim()
    if ($s -eq '*' -or $s -eq '') { return $null }
    if ($s.StartsWith('/')) {
        $rx = $s.Substring(1, $s.LastIndexOf('/') - 1)
        if ($rx -eq '.*') { return $null }
        return Get-Sample $rx
    }
    if ($s.StartsWith('"')) { $a = Get-Assumed $s; if ($null -ne $a) { return $a }; $l = @(Get-Strings $s); return $l[0] }
    if ($s.StartsWith('|')) { return Get-Number $s $base }
    if ($s -match '^(true|false)\b') { $a = Get-Assumed $s; if ($null -ne $a) { return $a }; return $Matches[1] }
    if ($s -match '^[yYmMdDhHsS:T\-?X]+$') { return Get-DateValue $s $base }
    if ($s -match '^-?\d') { return (($s -split '[,;]')[0]).Trim() }
    return $null
}

# Whether a value meets a primitive constraint: a list, a pattern or an interval.
function Test-Value([string]$spec, [string]$v) {
    $s = $spec.Trim()
    if ($s -eq '*' -or $s -eq '') { return $true }
    if ($s.StartsWith('/')) { $rx = $s.Substring(1, $s.LastIndexOf('/') - 1); return [regex]::IsMatch($v, '\A(?:' + $rx + ')\z') }
    if ($s.StartsWith('"')) { return (@(Get-Strings $s) -contains $v) }
    if ($s.StartsWith('|')) { return (Test-Interval $s $v) }
    if ($s -match '^(true|false)\b') { return (@([regex]::Matches(($s -split ';', 2)[0], 'true|false') | ForEach-Object { $_.Value }) -contains $v.ToLowerInvariant()) }
    if ($s -match '^[yYmMdDhHsS:T\-?X]+$') {
        $rx = [regex]::Escape($s) -replace 'yyyy', '\d{4}' -replace '(?i)(mm|dd|hh|ss)', '\d{2}' -replace '(\\\?){2}', '(\d{2})?'
        return [regex]::IsMatch($v, '\A' + $rx + '\z')
    }
    return $true
}

# Whether a number lies in an interval.
function Test-Interval([string]$spec, [string]$v) {
    $r = Read-Interval $spec
    if (-not $r.Ok) { return $true }
    $x = 0.0
    if (-not [double]::TryParse($v, [Globalization.NumberStyles]::Float, $inv, [ref]$x)) { return $false }
    if ($null -ne $r.Low) { if ($r.Low[1]) { if ($x -lt $r.Low[0]) { return $false } } elseif ($x -le $r.Low[0]) { return $false } }
    if ($null -ne $r.High) { if ($r.High[1]) { if ($x -gt $r.High[0]) { return $false } } elseif ($x -ge $r.High[0]) { return $false } }
    return $true
}

# Whether a value fits the XML Schema type of the element that holds it.
function Test-Base([string]$base, [string]$v) {
    switch ($base) {
        'date' { return ($v -match '^\d{4}-\d{2}-\d{2}$') }
        'dateTime' { return ($v -match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})?$') }
        'boolean' { return ($v -match '^(true|false|0|1)$') }
        { $_ -in @('integer', 'int', 'long') } { return ($v -match '^[+-]?\d+$') }
        { $_ -in @('double', 'decimal', 'float') } { $x = 0.0; return [double]::TryParse($v, [Globalization.NumberStyles]::Float, $inv, [ref]$x) }
        default { return $true }
    }
}

function Get-Literal($v, [string]$base) {
    if ($v -is [bool]) { return $v.ToString().ToLower() }
    if ($v -is [datetime]) { if ($base -eq 'date') { return $v.ToString('yyyy-MM-dd', $inv) } else { return $v.ToString('yyyy-MM-ddTHH:mm:ss', $inv) } }
    if ($v -is [double] -or $v -is [decimal] -or $v -is [single]) { return ([double]$v).ToString('R', $inv) }
    return [string]$v
}

# A value for a simple element nobody constrains, by its XML Schema type.
function Get-Blank([string]$base) {
    switch ($base) {
        'boolean' { return 'false' }
        'integer' { return '0' }
        'int' { return '0' }
        'double' { return '0' }
        'decimal' { return '0' }
        'date' { return (Get-DateValue 'yyyy-mm-dd' 'date') }
        'dateTime' { return $script:time }
        'time' { return '00:00:00' }
        'hexBinary' { return '00' }
        default { return 'string_value' }
    }
}

# ---------------------------------------------------------------- the instance

$doc = New-Object System.Xml.XmlDocument
[void]$doc.AppendChild($doc.CreateXmlDeclaration('1.0', 'UTF-8', 'yes'))

function New-El($parent, [string]$name) {
    $e = $doc.CreateElement($name, $script:ns)
    [void]$parent.AppendChild($e)
    return $e
}

function Set-Type($e, [string]$class) {
    $a = $doc.CreateAttribute('xsi', 'type', $xsiNs)
    $a.Value = $class
    [void]$e.Attributes.Append($a)
}

# An identifier for a record component or a party: an OID under 2.25 from a name-based UUID
# (version 5 layout, ISO/IEC 9834-8) of the archetype identifier, the time of the case, the content
# of the data file and a counter, so that the same input gives the same instance and different
# cases get different identifiers.
Add-Type -AssemblyName System.Numerics
function New-Oid {
    $script:oidCount++
    $b = $script:sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($script:archetypeId + '|' + $script:time + '|' + $script:dataHash + '|' + $script:oidCount))
    $u = New-Object byte[] 16; [Array]::Copy($b, $u, 16)
    $u[6] = ($u[6] -band 0x0F) -bor 0x50; $u[8] = ($u[8] -band 0x3F) -bor 0x80
    $le = New-Object byte[] 17; for ($i = 0; $i -lt 16; $i++) { $le[$i] = $u[15 - $i] }
    return '2.25.' + (New-Object System.Numerics.BigInteger (, $le)).ToString()
}

# The data types a plain value of the case suits, in order of preference: true or false a BL, a
# number a quantity, a date a DATE, a date and time a TS, any other string a text or a code.
function Get-KindClasses($value) {
    if ($null -eq $value -or $value -is [System.Management.Automation.PSCustomObject]) { return @() }
    if ($value -is [bool]) { return @('BL') }
    if ($value -is [int] -or $value -is [long] -or $value -is [double] -or $value -is [decimal]) { return @('PQ', 'INT', 'REAL') }
    if ($value -is [datetime] -or [string]$value -match '^\d{4}-\d\d-\d\dT') { return @('TS', 'DATE_TIME', 'SIMPLE_TEXT') }
    if ([string]$value -match '^\d{4}-\d\d-\d\d$') { return @('DATE', 'TS', 'SIMPLE_TEXT') }
    return @('SIMPLE_TEXT', 'CODED_TEXT', 'CV', 'CS', 'CE', 'CD')
}

# The class "_type" of the data names, if the schema has it as a concrete subtype of $declared;
# else a warning and $null.
function Resolve-DataType($value, [string]$declared, [string]$code) {
    $t = Get-Prop $value '_type'
    if ($null -eq $t) { return $null }
    $t = [string]$t
    if ($script:types.ContainsKey($t) -and -not (Test-Abstract $t) -and (Test-Derived $t $declared)) { return $t }
    [void]$script:warnings.Add($code + ': _type ' + $t + ' is not a concrete subtype of ' + $declared + ' - not used')
    return $null
}

# The class a data value of the case asks for: by "_type", else the alternative it fits.
function Select-Alternative($att, $value, [string]$code) {
    $alts = @($att.Children)
    if ($alts.Count -eq 0) { return $null }
    $t = Get-Prop $value '_type'
    if ($null -ne $t) {
        $x = $alts | Where-Object { $_.Class -eq $t } | Select-Object -First 1; if ($null -ne $x) { return $x }
        [void]$script:warnings.Add($code + '/' + $att.Name + ': _type ' + $t + ' is not allowed here')
    }
    # the language of a text without one in the data: the one the archetype allows for its script
    if ($null -eq $value -and $att.Name -eq 'language' -and $null -ne $script:textHint) {
        foreach ($o in $alts) {
            $cv = $o.Attrs | Where-Object { $_.Name -eq 'codeValue' } | Select-Object -First 1
            if ($null -ne $cv -and $null -ne $cv.Primitive -and @(@(Get-Strings $cv.Primitive) | Where-Object { $_ -like ($script:textHint + '*') }).Count -gt 0) { return $o }
        }
    }
    $c = Get-Prop $value '_code'
    if ($null -ne $c) { $x = $alts | Where-Object { $_.Code -eq $c } | Select-Object -First 1; if ($null -ne $x) { return $x } }
    if ($alts.Count -eq 1) { return $alts[0] }
    # a plain value: the alternative of the first data type it suits
    foreach ($k in (Get-KindClasses $value)) { $x = $alts | Where-Object { $_.Class -eq $k } | Select-Object -First 1; if ($null -ne $x) { return $x } }
    # an object - the first alternative whose fixed values agree with it
    foreach ($o in $alts) {
        $ok = $true
        foreach ($pa in $o.Attrs) {
            if ($null -eq $pa.Primitive) { continue }
            $v = $(if ($value -is [System.Management.Automation.PSCustomObject]) { Read-Prop $value $pa.Name } elseif ($pa.Name -in @('codeValue', 'originalText', 'value')) { $value } else { $null })
            if ($null -ne $v -and $v -isnot [System.Management.Automation.PSCustomObject] -and -not (Test-Value $pa.Primitive ([string]$v))) { $ok = $false }
        }
        if ($ok) { return $o }
    }
    return $alts[0]
}

# A data value object whose content the archetype fixes: only lists of strings, such as the code
# and code system of a language or of a character set.
function Test-Determined($o) {
    $prims = @($o.Attrs | Where-Object { $null -ne $_.Primitive })
    if ($prims.Count -eq 0 -or $prims.Count -ne @($o.Attrs).Count) { return $false }
    foreach ($a in $prims) { if (-not $a.Primitive.Trim().StartsWith('"')) { return $false } }
    return $true
}
# The part of a data type that a plain value of the case fills: the text of a text, the code of a
# coded value, the number of a quantity, the date or time of a date or time.
function Get-MainName([string]$type) {
    $names = @((Get-Particles $type) | ForEach-Object { $_.Name })
    foreach ($n in @('originalText', 'codeValue', 'code', 'value', 'time', 'date', 'oid', 'extension')) { if ($names -contains $n) { return $n } }
    return ''
}

# A plain value in an XML attribute (second edition) or in an element of its own (first edition).
function Write-Simple($e, $p, [string]$text) {
    if ($p.Attr) { $e.SetAttribute($p.Name, $text) } else { (New-El $e $p.Name).InnerText = $text }
}

# The value of a date or time type of the second edition, which the schema types only as a string.
function Get-TimeValue([string]$type) {
    $t = $script:timeDt
    switch ($type) {
        'DATE' { return $t.ToString('yyyy-MM-dd', $inv) }
        'TIME' { return $t.ToString('HH:mm:ss', $inv) }
        default { return $t.ToString('yyyy-MM-ddTHH:mm:ss', $inv) }
    }
}

# One element of the schema type $type, constrained by $obj (or not), with the data $value.
function Write-Content($e, [string]$type, $obj, $value, [string]$code) {
    $isRc = Test-Derived $type 'RECORD_COMPONENT'
    $mainName = Get-MainName $type
    $savedHint = $script:textHint
    if (Test-Derived $type 'TEXT') {
        $tx = $(if ($value -is [string]) { $value } elseif (Test-Prop $value 'originalText') { [string](Get-Prop $value 'originalText') } else { $null })
        if ($null -ne $tx) { $script:textHint = $(if ($tx -match '\p{IsCyrillic}') { 'bg' } elseif ($tx -match '[A-Za-z]') { 'en' } else { $null }) }
    }
    if ($null -ne $value -and $value -isnot [System.Management.Automation.PSCustomObject] -and ($isRc -or $mainName -eq '')) {
        [void]$script:warnings.Add($code + ': the plain value "' + [string]$value + '" has no place in ' + $type + ' - not used')
    }
    foreach ($p in (Get-Particles $type)) {
        $att = $null
        if ($null -ne $obj) { $att = $obj.Attrs | Where-Object { $_.Name -eq $p.Name } | Select-Object -First 1 }
        # {*} on an attribute of a data type (not a plain value) constrains nothing
        if ($null -ne $att -and $null -ne $att.Primitive -and -not $p.Simple -and -not $isRc) { $att = $null }
        $v = $null
        if ($isRc) { $v = $null }
        elseif (Test-Prop $value $p.Name) { $v = Get-Prop $value $p.Name }
        elseif ($p.Name -eq $mainName -and $value -isnot [System.Management.Automation.PSCustomObject] -and $null -ne $value) { $v = $value }

        if ($isRc -and $p.Name -eq 'name') {
            $n = New-El $e 'name'; Set-Type $n 'SIMPLE_TEXT'
            $t = $script:terms[$code]; if ($null -eq $t -or $t -eq '') { $t = $code }
            $o = New-El $n 'originalText'; $o.InnerText = $t
            continue
        }
        if ($isRc -and $p.Name -eq 'archetype_id') {
            if ($p.Simple) { Write-Simple $e $p $code }
            else {
                # an instance identifier: the archetype as its root, the node as its extension; the
                # extract around the composition has no archetype and gets an identifier of its own
                $c = New-El $e 'archetype_id'
                if ($code -eq '') { $c.SetAttribute('root', (New-Oid)) }
                else { $c.SetAttribute('root', $script:archetypeId); $c.SetAttribute('extension', $code) }
            }
            continue
        }
        if ($isRc -and $null -ne $att -and $null -eq $att.Primitive -and (Test-Derived $p.Type 'RECORD_COMPONENT')) { Write-Members $e $p $att $value $code; continue }

        if ($null -ne $att -and $null -ne $att.Primitive) {
            $lit = $null
            if ($null -ne $v -and $v -isnot [System.Management.Automation.PSCustomObject]) { $lit = Get-Literal $v $p.Base }
            elseif ($att.Min -ge 1 -or $p.Min -ge 1 -or $att.Primitive.Trim().StartsWith('"')) { $lit = Get-Default $att.Primitive $p.Base }
            if ($null -eq $lit -and $att.Primitive.Trim() -eq '*' -and ($att.Min -ge 1 -or $p.Min -ge 1)) { $lit = Get-Blank $p.Base }
            if ($null -eq $lit) {
                if ($att.Min -ge 1 -or $p.Min -ge 1) {
                    $lit = $(if ($null -ne $p.Fixed) { $p.Fixed } else { Get-Blank $p.Base })
                    [void]$script:warnings.Add($code + '/' + $p.Name + ': no value in the data; "' + $lit + '" may not meet the constraint ' + $att.Primitive)
                } else { continue }
            } elseif (-not (Test-Value $att.Primitive $lit)) {
                [void]$script:warnings.Add($code + '/' + $p.Name + ': "' + $lit + '" does not meet the constraint ' + $att.Primitive)
            } elseif (-not (Test-Base $p.Base $lit)) {
                [void]$script:warnings.Add($code + '/' + $p.Name + ': "' + $lit + '" is not a valid ' + $p.Base)
            }
            Write-Simple $e $p $lit
            continue
        }
        if ($null -ne $att) {
            # a data value or a part of one, constrained by an object of the archetype
            $items = @(); if ($null -ne $v) { $items = @($v) }
            if (-not $p.Many -and $items.Count -gt 1) { [void]$script:warnings.Add($code + '/' + $p.Name + ': ' + $items.Count + ' items in the data, the data type takes one - the first is used'); Set-Used @($items[1..($items.Count - 1)]) }
            if ($items.Count -eq 0) {
                if ($att.Min -lt 1 -and $p.Min -lt 1 -and -not $AllNodes) {
                    # optional, no data: written only if the archetype fixes its content (a code system, a language)
                    $fixed = @($att.Children | Where-Object { Test-Determined $_ })
                    if ($fixed.Count -eq 0) { continue }
                }
                $items = @($null)
            }
            foreach ($it in $items) {
                $o = Select-Alternative $att $it $code
                $c = New-El $e $p.Name
                $cls = $(if ($null -ne $o) { $o.Class } else { Get-FreeClass $p.Type $it $code })
                if ($cls -ne $p.Type -or (Test-Abstract $p.Type)) { Set-Type $c $cls }
                Write-Content $c $cls $o $it $(if ($null -ne $o) { $o.Code } else { $code })
                if (-not $p.Many) { break }
            }
            continue
        }
        # nothing in the archetype: the data, or what the schema requires
        if ($null -ne $v) {
            $items = @($v)
            foreach ($it in $items) {
                if ($p.Simple) {
                    $lit = Get-Literal $it $p.Base
                    if (-not (Test-Base $p.Base $lit)) { [void]$script:warnings.Add($code + '/' + $p.Name + ': "' + $lit + '" is not a valid ' + $p.Base) }
                    Write-Simple $e $p $lit; break
                }
                $c = New-El $e $p.Name
                $cls = Resolve-DataType $it $p.Type $code
                if ($null -eq $cls) { $cls = $(if (Test-Abstract $p.Type) { $script:concrete[$p.Type] } else { $p.Type }) }
                if ($cls -ne $p.Type) { Set-Type $c $cls }
                Write-Content $c $cls $null $it $code
                if (-not $p.Many) { break }
            }
            continue
        }
        if ($p.Min -lt 1) { continue }
        if ($p.Simple) {
            $txt = $(if ($null -ne $p.Fixed) { $p.Fixed } elseif (@('oid', 'root') -contains $p.Name) { New-Oid } elseif ($p.Name -eq 'time') { $script:time }
                elseif ($p.Name -eq 'rm_id') { 'ISO 13606-1:2019' }
                elseif ($p.Name -eq 'value' -and @('DATE_TIME', 'POINT_IN_TIME', 'DATE', 'TIME') -contains $type) { Get-TimeValue $type } else { Get-Blank $p.Base })
            Write-Simple $e $p $txt
            continue
        }
        $c = New-El $e $p.Name
        $cls = $p.Type; if (Test-Abstract $cls) { $cls = $script:concrete[$cls]; Set-Type $c $cls }
        if ($cls -eq 'OID') { (New-El $c 'oid').InnerText = New-Oid; continue }
        Write-Content $c $cls $null $null $code
    }
    $script:textHint = $savedHint
}

# The class of a data value the archetype does not constrain (matches {*}): by "_type" of the data,
# else by the kind of the value, else the concrete class for an abstract one.
function Get-FreeClass([string]$type, $value, [string]$code) {
    $t = Resolve-DataType $value $type $code
    if ($null -ne $t) { return $t }
    if (-not (Test-Abstract $type)) { return $type }
    $cls = $script:concrete[$type]
    foreach ($k in (Get-KindClasses $value)) { if ($script:types.ContainsKey($k) -and -not (Test-Abstract $k) -and (Test-Derived $k $type)) { $cls = $k; break } }
    if ($null -ne $value) { [void]$script:warnings.Add($code + ': the archetype allows any data value here; written as ' + $cls) }
    return $cls
}

# The nodes of a record component under one attribute (content, members, items, parts).
function Write-Members($e, $p, $att, $value, [string]$code) {
    $written = 0
    foreach ($o in $att.Children) {
        $d = Get-Prop $value $o.Code
        $items = @()
        if (Test-Prop $value $o.Code) { if ($d -is [array]) { $items = @($d) } else { $items = @(, $d) } }
        if ($items.Count -eq 0 -and $o.Min -ge 1) {
            if (Test-Prop $value $o.Code) { [void]$script:warnings.Add($o.Code + ': an empty list for a node the archetype requires - the node is written without data') }
            for ($k = 0; $k -lt $o.Min; $k++) { $items += , $null }
        }
        elseif ($items.Count -eq 0 -and $AllNodes -and $o.Max -ge 1 -and -not (Test-Prop $value $o.Code)) { $items = @($null) }
        $max = $(if ($att.Multiple) { $o.Max } else { [Math]::Min($o.Max, 1) })
        if ($items.Count -gt $max) {
            [void]$script:warnings.Add($o.Code + ': ' + $items.Count + ' items in the data, the archetype allows at most ' + $max + ' - the rest are left out')
            if ($max -lt 1) { Set-Used $items; $items = @() } else { Set-Used @($items[$max..($items.Count - 1)]); $items = @($items[0..($max - 1)]) }
        }
        foreach ($it in $items) {
            if ($written -gt 0 -and -not $att.Multiple) {
                if ($null -ne $it) { [void]$script:warnings.Add($code + '/' + $att.Name + ': the archetype allows one node here - ' + $o.Code + ' left out'); Set-Used $it }
                break
            }
            if ($written -ge $att.CMax) {
                if ($null -ne $it) { [void]$script:warnings.Add($code + '/' + $att.Name + ': the container allows at most ' + $att.CMax + ' nodes - ' + $o.Code + ' left out'); Set-Used $it }
                break
            }
            $c = New-El $e $p.Name
            Set-Type $c $o.Class
            if ($o.Class -eq 'ELEMENT') { Write-Element $c $o $it }
            else { Write-Content $c $o.Class $o $it $o.Code }
            $written++
        }
    }
    # the attribute or its container may require more nodes than the data and the required nodes give
    $need = [Math]::Min([Math]::Max($att.CMin, $att.Min), $att.CMax)
    foreach ($o in $att.Children) {
        if ($written -ge $need) { break }
        if ($o.Max -lt 1 -or (Test-Prop $value $o.Code) -or $o.Min -ge 1 -or $AllNodes) { continue }
        $c = New-El $e $p.Name
        Set-Type $c $o.Class
        if ($o.Class -eq 'ELEMENT') { Write-Element $c $o $null } else { Write-Content $c $o.Class $o $null $o.Code }
        $written++
    }
    if ($written -lt $need) { [void]$script:warnings.Add($att.Name + ': ' + $written + ' nodes, the archetype requires at least ' + $need) }
}

# An ELEMENT: the record component attributes, then its value - from the data, or required by the archetype.
function Write-Element($e, $o, $value) {
    $vatt = $o.Attrs | Where-Object { $_.Name -eq 'value' } | Select-Object -First 1
    Write-Content $e 'ELEMENT' (New-Object PSObject -Property @{ Attrs = @($o.Attrs | Where-Object { $_.Name -ne 'value' }) }) $null $o.Code
    if ($null -eq $vatt) { return }
    $has = ($null -ne $value -and -not ($value -is [System.Management.Automation.PSCustomObject] -and @($value.PSObject.Properties).Count -eq 0))
    # an optional value without data is left out
    if (-not $has -and $vatt.Min -lt 1 -and -not $AllNodes) { return }
    if (-not $has -and $vatt.Min -ge 1 -and $null -ne $script:case) { [void]$script:warnings.Add($o.Code + ': the archetype requires a value and the data give none - a default is written') }
    $alt = Select-Alternative $vatt $value $o.Code
    $c = New-El $e 'value'
    if ($null -eq $alt) {
        $cls = Get-FreeClass 'DATA_VALUE' $(if ($has) { $value } else { $null }) $o.Code
        Set-Type $c $cls
        Write-Content $c $cls $null $(if ($has) { $value } else { $null }) $o.Code
        return
    }
    Set-Type $c $alt.Class
    Write-Content $c $alt.Class $alt $(if ($has) { $value } else { $null }) $alt.Code
}

function Add-XsiNamespace($root) { $x = $doc.CreateAttribute('xmlns:xsi', 'http://www.w3.org/2000/xmlns/'); $x.Value = $xsiNs; [void]$root.Attributes.Append($x) }

$nodes = $null; if ($null -ne $script:case) { $nodes = Get-Prop $script:case 'nodes' }
$globals = @{}
foreach ($g in $set.GlobalElements.Values) { $globals[$g.QualifiedName.Name] = $g }
if ($globals.ContainsKey($tree.Class)) {
    # the first edition: the composition is the root element
    $root = $doc.CreateElement($tree.Class, $script:ns)
    [void]$doc.AppendChild($root)
    Add-XsiNamespace $root
    Write-Content $root $tree.Class $tree $nodes $tree.Code
} else {
    # the second edition: the only root element is the extract (EHR_EXTRACT), which holds the
    # composition in the element whose type the class of the archetype has
    $g = @($globals.Values)[0]
    $wtype = $g.ElementSchemaType.QualifiedName.Name
    $holder = (Get-Particles $wtype) | Where-Object { -not $_.Attr -and (Test-Derived $tree.Class $_.Type) } | Select-Object -First 1
    if ($null -eq $holder) { throw ('The schema has no root element for ' + $tree.Class + '.') }
    $root = $doc.CreateElement($g.QualifiedName.Name, $script:ns)
    [void]$doc.AppendChild($root)
    Add-XsiNamespace $root
    $att = New-Object PSObject -Property @{ Name = $holder.Name; Min = 1; Multiple = $true; CMin = 1; Primitive = $null; Children = @($tree) }
    $wrap = New-Object PSObject -Property @{ Class = $wtype; Code = ''; Min = 1; Max = 1; Attrs = @($att) }
    $wrapData = [PSCustomObject]@{}
    $wrapData | Add-Member -NotePropertyName $tree.Code -NotePropertyValue $(if ($null -ne $nodes) { $nodes } else { [PSCustomObject]@{} })
    Write-Content $root $wtype $wrap $wrapData ''
}

# Keys of the data file that were not used: not a node at that place, or not a field of the data type.
function Get-Unused($o, [string]$path, $acc) {
    if ($o -is [System.Management.Automation.PSCustomObject]) {
        foreach ($p in $o.PSObject.Properties) {
            $q = $(if ($path -eq '') { $p.Name } else { $path + '/' + $p.Name })
            if (-not $script:usedProps.Contains($p)) { [void]$acc.Add($q) } else { Get-Unused $p.Value $q $acc }
        }
    } elseif ($o -is [System.Array]) { for ($i = 0; $i -lt $o.Count; $i++) { Get-Unused $o[$i] ($path + '[' + $i + ']') $acc } }
}
if ($null -ne $script:case) {
    $unused = New-Object System.Collections.ArrayList
    Get-Unused $script:case '' $unused
    foreach ($k in $unused) { [void]$script:warnings.Add($k + ': not used - not a node at this place or not a field of the data type') }
}

$settings = New-Object System.Xml.XmlWriterSettings
$settings.Indent = $true
$settings.IndentChars = '    '
$settings.Encoding = New-Object System.Text.UTF8Encoding($false)
$outPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
$w = [System.Xml.XmlWriter]::Create($outPath, $settings)
$doc.Save($w); $w.Close()

Write-Host ('Written: ' + $outPath)
foreach ($m in $script:warnings) { Write-Host ('  warning: ' + $m) }
