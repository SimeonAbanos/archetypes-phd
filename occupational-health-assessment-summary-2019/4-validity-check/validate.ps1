# Validity check of archetype instances - EN ISO 13606, second edition (2019), ADL 2.
# Run it through the .cmd files next to it. It reads the folder above and changes nothing.
#   validate-1-structural-rm.cmd        step 1: every instance against the XML schema of the
#                                       Reference Model (RM) of EN ISO 13606-1:2019
#   validate-2-semantic-archetype.cmd   step 2: every instance against the operational template of
#                                       the archetype (OPT 2, in JSON): whether every node is one the
#                                       archetype defines, in its place, of its class and as many times
#                                       as it allows, whether the attributes it requires are there and
#                                       their containers hold as many members as allowed, the data type
#                                       of every value, and every primitive value - texts, codes, code
#                                       systems, units, numbers and dates - against its pattern, list
#                                       or interval
#   validate-all.cmd                    step 1, then step 2 for the instances valid in step 1
# The file name of an instance may state the result it should have, and the run reports
# whether it gets it:
#   instance-valid*, instance-invalid-structural-rm*, instance-invalid-semantic-archetype*
param([ValidateSet('all', '1', '2')][string]$Step = 'all')

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path

# '1 error', '2 errors'
function Get-Count([int]$n, [string]$word) { if ($n -eq 1) { return '1 ' + $word } else { return $n.ToString() + ' ' + $word + 's' } }
$dir  = Split-Path -Parent $here
$sep  = [IO.Path]::DirectorySeparatorChar
$inv  = [Globalization.CultureInfo]::InvariantCulture
$xsi  = 'http://www.w3.org/2001/XMLSchema-instance'

# ---------------------------------------------------------------- the files of the set

# Files under the folder above, its own files first, the folder of the script excepted.
function Get-SetFiles([string]$filter) {
    $f = @(Get-ChildItem -LiteralPath $dir -Filter $filter -File -Recurse |
        Where-Object { -not $_.FullName.StartsWith($here + $sep) })
    return @($f | Sort-Object @{ Expression = { if ($_.DirectoryName -eq $dir) { 0 } else { 1 } } }, FullName)
}

function Get-Relative([string]$path) { return $path.Substring($dir.Length + 1) }

# ---------------------------------------------------------------- step 1: XML schema

$script:schemaSet = $null
function Open-Schema([string]$xsd) {
    $x = New-Object System.Xml.XmlDocument
    $x.Load($xsd)
    $set = New-Object System.Xml.Schema.XmlSchemaSet
    $set.XmlResolver = New-Object System.Xml.XmlUrlResolver
    $tns = $x.DocumentElement.GetAttribute('targetNamespace')
    $null = $set.Add($(if ($tns -eq '') { $null } else { $tns }), $xsd)
    $set.Compile()
    $script:schemaSet = $set
}

function Test-Schema([string]$path) {
    $st = New-Object System.Xml.XmlReaderSettings
    $st.ValidationType = [System.Xml.ValidationType]::Schema
    $st.Schemas = $script:schemaSet
    $script:errs = 0
    $script:first = ''
    $st.add_ValidationEventHandler({
        param($s, $e)
        $script:errs++
        if ($script:first -eq '') { $script:first = $e.Message }
    })
    $root = $null
    try {
        $r = [System.Xml.XmlReader]::Create($path, $st)
        try {
            while ($r.Read()) {
                if ($null -eq $root -and $r.NodeType -eq [System.Xml.XmlNodeType]::Element) { $root = New-Object System.Xml.XmlQualifiedName($r.LocalName, $r.NamespaceURI) }
            }
        } finally { $r.Close() }
    } catch {
        return New-Object PSObject -Property @{ Ok = $false; Text = 'the instance could not be read'; Detail = @($_.Exception.Message) }
    }
    # a root element the schema does not declare - in a namespace, for one - is not validated at
    # all: the validator gives only a warning, so it would pass without an error. It is the first
    # cause of whatever else the validator reports.
    if ($null -ne $root -and -not $script:schemaSet.GlobalElements.Contains($root)) {
        $script:errs++
        $script:first = 'The root element ' + $(if ($root.Namespace -ne '') { '{' + $root.Namespace + '}' } else { '' }) + $root.Name + ' is not declared in the schema.'
    }
    if ($script:errs -eq 0) { return New-Object PSObject -Property @{ Ok = $true; Text = ''; Detail = @() } }
    return New-Object PSObject -Property @{ Ok = $false; Text = (Get-Count $script:errs 'error'); Detail = @($script:first) }
}

# ---------------------------------------------------------------- step 2: the operational template

# The record components: an instance names the node of each with archetype_id (root: the archetype,
# extension: the node); the nodes of the data values have no identifier in the instance.
$script:rc = @('COMPOSITION', 'SECTION', 'ENTRY', 'CLUSTER', 'ELEMENT')
$script:prim = @('C_STRING', 'C_INTEGER', 'C_REAL', 'C_BOOLEAN', 'C_DATE', 'C_DATE_TIME', 'C_TIME', 'C_DURATION', 'C_TERMINOLOGY_CODE')

function Read-Opt([string]$path) {
    $j = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    $script:opt = $j
    $script:archetypeId = $j.archetype_id.value
    if ($null -eq $script:archetypeId) { $script:archetypeId = $j.archetype_id.full_id }
    $script:nNodes = 0; $script:nPrim = 0
    Get-OptStats $j.definition
}

function Get-OptStats($o) {
    if ($script:rc -contains $o.rm_type_name) { $script:nNodes++ }
    foreach ($a in @($o.attributes)) {
        if ($null -eq $a) { continue }
        foreach ($c in @($a.children)) {
            if ($null -eq $c) { continue }
            if ($script:prim -contains $c._type) { if (@('C_STRING', 'C_INTEGER', 'C_REAL', 'C_BOOLEAN') -contains $c._type) { $script:nPrim++ } } else { Get-OptStats $c }
        }
    }
}

# An interval of the template as lower and upper bound; the upper bound is -1 when unbounded.
function Get-Bounds($iv) {
    if ($null -eq $iv) { return $null }
    $lo = $(if ($iv.lower_unbounded -or $null -eq $iv.lower) { 0 } else { [int]$iv.lower })
    $hi = $(if ($iv.upper_unbounded -or $null -eq $iv.upper) { -1 } else { [int]$iv.upper })
    return @($lo, $hi)
}
function Test-Bounds($b, [int]$n) { return ($n -ge $b[0]) -and ($b[1] -lt 0 -or $n -le $b[1]) }
function Format-Bounds($b) { if ($b[1] -lt 0) { return $b[0].ToString() + '..*' } else { return $b[0].ToString() + '..' + $b[1] } }

# Exact comparison of two strings, code unit by code unit: -ceq follows the rules of a culture, which
# ignore zero-width characters and the soft hyphen and equate composed and decomposed letters.
function Test-Same($a, $b) { return [string]::Equals([string]$a, [string]$b, [StringComparison]::Ordinal) }

function Get-Label($o) {
    $t = $(if ($null -ne $o.term -and $o.term.text -ne '') { $o.term.text } else { $o.rm_type_name })
    return $t + ' (' + $o.node_id + ')'
}

# A number against an interval of C_INTEGER or C_REAL, with its open and closed ends.
function Test-NumberInterval($iv, [double]$x) {
    if (-not $iv.lower_unbounded -and $null -ne $iv.lower) {
        $lo = [double]$iv.lower
        if ($iv.lower_included -eq $false) { if (-not ($x -gt $lo)) { return $false } } elseif (-not ($x -ge $lo)) { return $false }
    }
    if (-not $iv.upper_unbounded -and $null -ne $iv.upper) {
        $hi = [double]$iv.upper
        if ($iv.upper_included -eq $false) { if (-not ($x -lt $hi)) { return $false } } elseif (-not ($x -le $hi)) { return $false }
    }
    return $true
}
function Format-NumberInterval($iv) {
    $l = $(if ($iv.lower_unbounded -or $null -eq $iv.lower) { '' } else { $(if ($iv.lower_included -eq $false) { '>' } else { '>=' }) + ([double]$iv.lower).ToString($inv) })
    $u = $(if ($iv.upper_unbounded -or $null -eq $iv.upper) { '' } else { $(if ($iv.upper_included -eq $false) { '<' } else { '<=' }) + ([double]$iv.upper).ToString($inv) })
    return (@($l, $u) | Where-Object { $_ -ne '' }) -join ' and '
}

# The patterns are matched as Java (and so Archie) matches them: \d, \s and \w stand for ASCII
# digits, white space and word characters, and . matches any character but a line terminator. In .NET
# they also match other characters, so they are written out before the pattern is compiled. A ] right
# after the [ or [^ that opens a class is a literal.
function Convert-Pattern([string]$p) {
    $sb = New-Object System.Text.StringBuilder
    $inClass = $false
    $classStart = -1
    $ascii = @{ 'd' = '0-9'; 's' = ' \t\n\r\f\v'; 'w' = 'A-Za-z0-9_' }
    for ($i = 0; $i -lt $p.Length; $i++) {
        $ch = [string]$p[$i]
        if ($ch -eq '\' -and $i + 1 -lt $p.Length) {
            $i++
            $n = [string]$p[$i]
            $low = $n.ToLowerInvariant()
            if ($ascii.ContainsKey($low)) {
                $set = $ascii[$low]
                if ($n -ceq $low) { [void]$sb.Append($(if ($inClass) { $set } else { '[' + $set + ']' })) }
                elseif (-not $inClass) { [void]$sb.Append('[^' + $set + ']') }
                else { [void]$sb.Append('\').Append($n) }
            } else { [void]$sb.Append('\').Append($n) }
            continue
        }
        if (-not $inClass -and $ch -eq '[') {
            $inClass = $true
            [void]$sb.Append($ch)
            if ($i + 1 -lt $p.Length -and [string]$p[$i + 1] -eq '^') { $i++; [void]$sb.Append('^') }
            $classStart = $i
            continue
        }
        if ($inClass -and $ch -eq ']' -and $i -gt $classStart + 1) { $inClass = $false }
        # . matches any character but a line terminator of Java (in .NET it would match CR and others)
        if (-not $inClass -and $ch -eq '.') { [void]$sb.Append('[^\n\r\u0085\u2028\u2029]'); continue }
        [void]$sb.Append($ch)
    }
    return $sb.ToString()
}

# A number as XML Schema writes it, INF and NaN included.
function Get-Number([string]$v, [ref]$x) {
    $s = $v.Trim()
    if ($s -ceq 'INF' -or $s -ceq '+INF') { $x.Value = [double]::PositiveInfinity; return $true }
    if ($s -ceq '-INF') { $x.Value = [double]::NegativeInfinity; return $true }
    if ($s -ceq 'NaN') { $x.Value = [double]::NaN; return $true }
    $d = 0.0
    if (-not [double]::TryParse($s, [Globalization.NumberStyles]::Float, $inv, [ref]$d)) { return $false }
    $x.Value = $d
    return $true
}

# A primitive value of the instance - an XML attribute - against its constraint: '' when it
# conforms, the reason when not, and $null for a kind of constraint this check does not cover.
function Test-Primitive($c, [string]$v) {
    $list = @($c.constraint | Where-Object { $null -ne $_ })
    switch ($c._type) {
        'C_STRING' {
            if ($list.Count -eq 0) { return '' }
            foreach ($s in $list) {
                $s = [string]$s
                if ($s.Length -ge 2 -and (($s.StartsWith('/') -and $s.EndsWith('/')) -or ($s.StartsWith('^') -and $s.EndsWith('^')))) {
                    $rx = New-Object System.Text.RegularExpressions.Regex('\A(?:' + (Convert-Pattern $s.Substring(1, $s.Length - 2)) + ')\z')
                    if ($rx.IsMatch($v)) { return '' }
                } elseif (Test-Same $s $v) { return '' }
            }
            return "'" + $v + "' does not match " + (($list | ForEach-Object { $q = [string]$_; if ($q.StartsWith('/') -or $q.StartsWith('^')) { $q } else { '"' + $q + '"' } }) -join ', ')
        }
        { $_ -eq 'C_INTEGER' -or $_ -eq 'C_REAL' } {
            $x = 0.0
            if (-not (Get-Number $v ([ref]$x))) { return "'" + $v + "' is not a number" }
            if ($c._type -eq 'C_INTEGER' -and $v.Trim() -notmatch '^[+-]?[0-9]+$') { return "'" + $v + "' is not an integer" }
            if ($list.Count -eq 0) { return '' }
            foreach ($iv in $list) { if (Test-NumberInterval $iv $x) { return '' } }
            return $v + ' is outside ' + (($list | ForEach-Object { Format-NumberInterval $_ }) -join ', or ')
        }
        'C_BOOLEAN' {
            if ($list.Count -eq 0) { return '' }
            $b = $v.Trim().ToLowerInvariant(); if ($b -eq '1') { $b = 'true' } elseif ($b -eq '0') { $b = 'false' }
            if (@($list | Where-Object { ([string]$_).ToLowerInvariant() -eq $b }).Count -gt 0) { return '' }
            return "'" + $v + "' is not one of " + ($list -join ', ')
        }
        default { return $null }
    }
}

# The class an element of the instance states with xsi:type, or '' when it states none.
function Get-TypeName($el) {
    $t = $el.GetAttribute('type', $xsi).Trim()
    if ($t -ne '') { $t = ($t -split ':')[-1] }
    return $t
}

# Whether a class of the instance is the class of the template or one of its descendants in the
# XML schema of the reference model, such as DURATION for PHYSICAL_QUANTITY.
function Test-Conforms([string]$actual, [string]$required) {
    # ADL 2 matches type names regardless of letter case (ADL 2, section 4.3.6)
    if ([string]::Equals($actual, $required, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    $q = New-Object System.Xml.XmlQualifiedName($actual, '')
    $ty = $script:schemaSet.GlobalTypes[$q]
    while ($null -ne $ty) {
        if ([string]::Equals($ty.Name, $required, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        $ty = $ty.BaseXmlSchemaType
    }
    return $false
}

# The objects of the template a child element of the instance may stand for: the record component
# with the code of its node, or the data values of its class; a value with no class in the instance
# (language, unit) may stand for any of the alternatives.
function Find-Objects($a, $el) {
    $ai = $el.SelectSingleNode("*[local-name()='archetype_id']")
    if ($null -ne $ai) {
        $code = $ai.GetAttribute('extension')
        return @($a.children | Where-Object { $null -ne $_ -and (Test-Same $_.node_id $code) })
    }
    $t = Get-TypeName $el
    $cands = @($a.children | Where-Object { $null -ne $_ -and $script:prim -notcontains $_._type })
    if ($t -eq '') { return $cands }
    return @($cands | Where-Object { Test-Conforms $t $_.rm_type_name })
}

# The object of the template one element of the instance conforms to, tested against each
# alternative; $null, with the reason recorded, when it conforms to none.
function Resolve-Object($a, $x, [string]$label, [string]$name, $kids) {
    $cs = @(Find-Objects $a $x)
    # a data value: an alternative excluded with occurrences {0} rules out a value of its class or a
    # subclass of it, unless an allowed alternative the value conforms to is of that class or a
    # subclass of it - the most specific alternative decides (following ADL 2, sections 4.3.6.1
    # and 4.3.6.2, which do not cover an allowed alternative below an excluded class); the allowed
    # alternatives are tried. A record component excluded with {0} is counted with the occurrences
    # of its node.
    if ($null -eq $x.SelectSingleNode("*[local-name()='archetype_id']")) {
        $t0 = Get-TypeName $x
        $ex0 = @($cs | Where-Object { $o0 = Get-Bounds $_.occurrences; $null -ne $o0 -and $o0[1] -eq 0 })
        $cs = @($cs | Where-Object { $ex0 -notcontains $_ })
        $hit = @($ex0 | Where-Object { $e = $_.rm_type_name; $t0 -eq '' -or ((Test-Conforms $t0 $e) -and @($cs | Where-Object { Test-Conforms $_.rm_type_name $e }).Count -eq 0) }).Count -gt 0
        if ($hit -and ($t0 -ne '' -or $cs.Count -eq 0)) {
            $what = $(if ($t0 -ne '') { 'data type ' + $t0 } else { 'the value' })
            $script:bad += ($label + ', ' + $name + ': ' + $what + ' is excluded by the archetype'); return $null
        }
    }
    if ($cs.Count -eq 0) {
        $ai = $x.SelectSingleNode("*[local-name()='archetype_id']")
        if ($null -ne $ai) { $script:bad += ($label + ', ' + $name + ": node '" + $ai.GetAttribute('extension') + "' is not one the archetype defines here") }
        else {
            $tn = Get-TypeName $x; if ($tn -eq '') { $tn = '(none stated)' }
            $script:bad += ($label + ', ' + $name + ': data type ' + $tn + ', the archetype allows ' + ((@($kids | ForEach-Object { $_.rm_type_name }) | Sort-Object -Unique) -join ' or '))
        }
        return $null
    }
    if ($cs.Count -eq 1) { Test-Object $x $cs[0] ($label + ', ' + $name); return $cs[0] }
    # alternatives of one class: the value conforms when it conforms to one of them
    $save = $script:bad; $n0 = $script:count; $first = @()
    foreach ($k in $cs) {
        $script:bad = @(); $script:count = $n0
        Test-Object $x $k ($label + ', ' + $name)
        if ($script:bad.Count -eq 0) { $script:bad = $save; return $k }
        $first += $script:bad[0]
    }
    $script:bad = $save; $script:count = $n0 + 1
    $script:bad += ($label + ', ' + $name + ': conforms to none of the ' + $cs.Count + ' alternatives - ' + ($first -join '; '))
    return $null
}

# One element of the instance against one object of the template, and what lies under it. An object
# without a term of its own, such as the unit of a quantity, is named after its parent and attribute.
function Test-Object($el, $o, [string]$ctx = '') {
    $script:count++
    $label = $(if (($null -eq $o.term -or $o.term.text -eq '') -and $ctx -ne '') { $ctx } else { Get-Label $o })
    $t = Get-TypeName $el
    if ($t -ne '' -and -not (Test-Conforms $t $o.rm_type_name)) { $script:bad += ($label + ': class ' + $t + ', the archetype requires ' + $o.rm_type_name); return }
    if ($script:rc -contains $o.rm_type_name) {
        $ai = $el.SelectSingleNode("*[local-name()='archetype_id']")
        if ($null -eq $ai) { $script:bad += ($label + ': no archetype_id'); return }
        if (-not (Test-Same $ai.GetAttribute('root') $script:archetypeId)) { $script:bad += ($label + ": archetype_id root '" + $ai.GetAttribute('root') + "', the archetype is " + $script:archetypeId) }
    }
    foreach ($a in @($o.attributes)) {
        if ($null -eq $a) { continue }
        $name = $a.rm_attribute_name
        $kids = @($a.children | Where-Object { $null -ne $_ })
        $ex = Get-Bounds $a.existence
        $xs = @($el.SelectNodes("*[local-name()='" + $name + "']"))
        $has = $el.HasAttribute($name) -or $xs.Count -gt 0
        if ($null -ne $ex -and -not (Test-Bounds $ex $(if ($has) { 1 } else { 0 }))) { $script:bad += ($label + ': ' + $name + $(if ($has) { ' is not allowed' } else { ' is required' })); continue }
        # only the existence of the attribute is constrained
        if ($kids.Count -eq 0) { continue }
        if ($script:prim -contains $kids[0]._type) {
            if ($el.HasAttribute($name)) {
                $msg = Test-Primitive $kids[0] $el.GetAttribute($name)
                if ($null -ne $msg) { $script:count++ }
                if ($null -ne $msg -and $msg -ne '') { $script:bad += ($label + ', ' + $name + ': ' + $msg) }
            }
            continue
        }
        if (-not $a.multiple) {
            # a single value, which must conform to one of the alternatives; the occurrences of the
            # alternatives are not counted when the attribute is absent - its existence decides that
            if ($xs.Count -gt 1) { $script:bad += ($label + ': ' + $name + ' holds ' + $xs.Count + ' values, the reference model allows one') }
            foreach ($x in $xs) { [void](Resolve-Object $a $x $label $name $kids) }
            continue
        }
        # a container: an absent container counts as an empty one
        if ($null -ne $a.cardinality) {
            $cb = Get-Bounds $a.cardinality.interval
            if (-not (Test-Bounds $cb $xs.Count)) { $script:bad += ($label + ': ' + $name + ' holds ' + $xs.Count + ', the archetype allows ' + (Format-Bounds $cb)) }
        }
        $seen = @{}
        foreach ($x in $xs) {
            $c = Resolve-Object $a $x $label $name $kids
            if ($null -eq $c) { continue }
            $k = [string]$c.node_id
            if ($seen.ContainsKey($k)) { $seen[$k]++ } else { $seen[$k] = 1 }
        }
        foreach ($c in $kids) {
            $oc = Get-Bounds $c.occurrences
            if ($null -eq $oc) { continue }
            $n = $(if ($seen.ContainsKey([string]$c.node_id)) { $seen[[string]$c.node_id] } else { 0 })
            if (-not (Test-Bounds $oc $n)) { $script:bad += ((Get-Label $c) + ' occurs ' + $(if ($n -eq 1) { 'once' } else { $n.ToString() + ' times' }) + ' under ' + $label + ', the archetype allows ' + (Format-Bounds $oc)) }
        }
    }
}

function Test-Archetype([string]$path) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.Load($path)
    $script:count = 0; $script:bad = @()
    $def = $script:opt.definition
    $comps = @($doc.DocumentElement.SelectNodes("*[local-name()='compositions']"))
    $script:count++
    if ($comps.Count -eq 0) { $script:bad += 'the extract holds no composition' }
    foreach ($c in $comps) {
        $ai = $c.SelectSingleNode("*[local-name()='archetype_id']")
        if ($null -eq $ai -or -not (Test-Same $ai.GetAttribute('extension') $def.node_id)) { $script:bad += ('the composition is not the root node ' + (Get-Label $def) + ' of the archetype'); continue }
        Test-Object $c $def
    }
    return New-Object PSObject -Property @{ Count = $script:count; Bad = $script:bad; Unit = 'check' }
}

# ---------------------------------------------------------------- output

# The output is kept within this many columns, so that it reads in a narrow window.
$script:Width = 94

# Breaks a text into lines of at most $width characters, at spaces; a longer word is cut.
function Split-Words([string]$text, [int]$width) {
    $lines = @()
    $cur = ''
    foreach ($w in ($text -split ' ')) {
        if ($cur -eq '') { $cur = $w }
        elseif (($cur.Length + 1 + $w.Length) -le $width) { $cur += ' ' + $w }
        else { $lines += $cur; $cur = $w }
    }
    $lines += $cur
    $out = @()
    foreach ($l in $lines) {
        while ($l.Length -gt $width) { $out += $l.Substring(0, $width); $l = $l.Substring($width) }
        $out += $l
    }
    return $out
}

# A label in the left column and its text; a text too long for one line continues under it.
function Write-Line([string]$label, [string]$text, [string]$color = '') {
    $w = $script:Width - 12
    $lines = $(if ($text.Length -le $w) { @($text) } else { @(Split-Words $text $w) })
    $first = $true
    foreach ($l in $lines) {
        $t = '  ' + $(if ($first) { $label.PadRight(10) } else { ' ' * 10 }) + $l
        $first = $false
        if ($color -eq '') { Write-Host $t } else { Write-Host $t -ForegroundColor $color }
    }
}

function Write-Rule { Write-Host ('  ' + ('-' * ($script:Width - 2))) -ForegroundColor DarkGray }

# A message with control characters, invisible characters and spaces other than U+0020 shown escaped
# (\n, \u200B, \u00A0), so that it keeps its lines and shows what differs.
function Format-Message([string]$m) {
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $m.ToCharArray()) {
        $cat = [Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch)
        if ($ch -eq "`n") { [void]$sb.Append('\n') } elseif ($ch -eq "`r") { [void]$sb.Append('\r') } elseif ($ch -eq "`t") { [void]$sb.Append('\t') }
        elseif ($cat -eq [Globalization.UnicodeCategory]::Control -or $cat -eq [Globalization.UnicodeCategory]::Format -or
                $cat -eq [Globalization.UnicodeCategory]::LineSeparator -or $cat -eq [Globalization.UnicodeCategory]::ParagraphSeparator -or
                ($cat -eq [Globalization.UnicodeCategory]::SpaceSeparator -and $ch -ne ' ')) {
            [void]$sb.Append('\u' + ([int]$ch).ToString('X4'))
        } else { [void]$sb.Append($ch) }
    }
    return $sb.ToString()
}

# One step of one instance: the result, whether it is the expected one, and the details.
function Write-Step([string]$step, [bool]$ok, [string]$text, $detail, [string]$expect) {
    $res = $(if ($ok) { 'VALID' } else { 'INVALID' })
    if ($text -ne '') { $res += ' - ' + $text }
    $color = $(if ($ok) { 'Green' } else { 'Red' })
    $verdict = ''
    if ($expect -ne '') {
        $match = ($expect -eq 'valid') -eq $ok
        $res = $res.PadRight(32)
        # The verdict has its own colour: green whenever the result is the expected one, even for INVALID.
        $verdict = $(if ($match) { 'as expected' } else { 'NOT AS EXPECTED' })
        if ($match) { $script:matched++ } else { $script:mismatch++ }
    }
    if ($verdict -eq '') {
        Write-Host ('    ' + $step.PadRight(21) + $res) -ForegroundColor $color
    } else {
        Write-Host ('    ' + $step.PadRight(21) + $res) -ForegroundColor $color -NoNewline
        Write-Host $verdict -ForegroundColor $(if ($match) { 'Green' } else { 'Red' })
    }
    $d = @($detail)
    foreach ($x in @($d | Select-Object -First 5)) {
        foreach ($l in (Split-Words (Format-Message ([string]$x)) ($script:Width - 25))) { Write-Host ('    ' + (' ' * 21) + $l) -ForegroundColor $color }
    }
    if ($d.Count -gt 5) { Write-Host ('    ' + (' ' * 21) + '... and ' + ($d.Count - 5) + ' more') -ForegroundColor $color }
    if (-not $ok) { $script:instanceOk = $false }
}

# The result the name of an instance states for a step: valid, invalid, or nothing.
function Get-Expected([string]$name, [string]$step) {
    $n = $name.ToLowerInvariant()
    if ($n.StartsWith('instance-valid')) { return 'valid' }
    if ($n.StartsWith('instance-invalid-structural')) { if ($step -eq '2') { return '' } else { return 'invalid' } }
    if ($n.StartsWith('instance-invalid-semantic')) { if ($step -eq '1') { return 'valid' } else { return 'invalid' } }
    return ''
}

function Get-Order([string]$name) {
    $n = $name.ToLowerInvariant()
    if ($n.StartsWith('instance-valid')) { return 0 }
    if ($n.StartsWith('instance-invalid-structural')) { return 2 }
    if ($n.StartsWith('instance-invalid-semantic')) { return 3 }
    return 1
}

# ---------------------------------------------------------------- run

# The window stays open whatever happens, so that an error can be read.
try {
    Clear-Host
    Write-Host '  VALIDITY CHECK OF ARCHETYPE INSTANCES - EN ISO 13606:2019, ADL 2' -ForegroundColor Cyan
    Write-Line 'Folder' (Split-Path $dir -Leaf)
    $rm = @(Get-SetFiles 'ISO13606-2018-RM.xsd') | Select-Object -First 1
    $optFile = @(Get-SetFiles '*.opt2.json') | Select-Object -First 1
    if ($null -eq $rm) { Write-Line '' 'No XML schema of the reference model (ISO13606-2018-RM.xsd) in this folder.' 'Yellow'; return }
    if ($null -eq $optFile) { Write-Line '' 'No operational template (.opt2.json) in this folder.' 'Yellow'; return }
    Write-Line 'What' 'Each instance - a sample record in XML - is checked against its model.'
    Write-Line '' 'Step 1 checks its structure, step 2 its nodes and values.'
    Write-Line '' 'An instance is valid when it passes both. The files are only read.'
    Open-Schema $rm.FullName
    Write-Line 'Step 1' 'Structural validity: against the XML schema of the Reference Model (RM)'
    Write-Line '' 'of EN ISO 13606-1:2019 (final draft, version 20171110-FDIS)'
    Write-Line '' (Get-Relative $rm.FullName)
    Read-Opt $optFile.FullName
    Write-Line 'Step 2' 'Semantic validity: against the operational template of the archetype'
    Write-Line '' $script:archetypeId
    Write-Line '' (Get-Relative $optFile.FullName)
    Write-Line '' ('checked: ' + $script:nNodes + ' nodes - code, place, class and number of occurrences,')
    Write-Line '' '         the attributes they require and the size of their containers,'
    Write-Line '' ('         the data type of every value and ' + $script:nPrim + ' primitive constraints -')
    Write-Line '' '         patterns, lists and intervals of texts, codes, units, numbers, dates'
    Write-Line 'Note' 'The archetype itself is checked in ADL Workbench and Archie,' 'DarkGray'
    Write-Line '' 'against the Archetype Object Model (AOM 2), not here.' 'DarkGray'
    if ($Step -eq '1') { Write-Line 'This run' 'Step 1 only.' 'Yellow' }
    elseif ($Step -eq '2') { Write-Line 'This run' 'Step 2 only.' 'Yellow' }

    $files = @(Get-SetFiles '*.xml' | Sort-Object @{ Expression = { Get-Order $_.Name } }, FullName)
    if ($files.Count -eq 0) { Write-Host ''; Write-Line '' 'No instance (.xml) in this folder.' 'Yellow'; return }

    # what the file names mean, when at least one of them states an expected result
    if (@($files | Where-Object { (Get-Expected $_.Name '1') -ne '' }).Count -gt 0) {
        Write-Line 'Expected' 'The file name of an instance states the result it should have:'
        Write-Line '' ('instance-valid'.PadRight(37) + 'valid in both steps')
        Write-Line '' ('instance-invalid-structural-rm'.PadRight(37) + $(if ($Step -eq '2') { 'invalid in step 1, not judged in step 2' } else { 'invalid in step 1, step 2 not run' }))
        Write-Line '' ('instance-invalid-semantic-archetype'.PadRight(37) + 'valid in step 1, invalid in step 2')
    }
    Write-Rule
    $script:matched = 0; $script:mismatch = 0; $valid = 0

    foreach ($f in $files) {
        $name = $f.Name
        $script:instanceOk = $true
        Write-Host ('  ' + (Get-Relative $f.FullName))
        $skip = $false
        if ($Step -ne '2') {
            $r = Test-Schema $f.FullName
            Write-Step 'Step 1 structural' $r.Ok $r.Text $r.Detail (Get-Expected $name '1')
            if (-not $r.Ok -and $Step -eq 'all') {
                Write-Host ('    ' + 'Step 2 semantic'.PadRight(21) + 'not run - the instance is invalid in step 1') -ForegroundColor DarkGray
                $skip = $true
            }
        }
        if ($Step -ne '1' -and -not $skip) {
            try {
                $t = Test-Archetype $f.FullName
                if ($t.Bad.Count -eq 0) { Write-Step 'Step 2 semantic' $true (Get-Count $t.Count $t.Unit) @() (Get-Expected $name '2') }
                else { Write-Step 'Step 2 semantic' $false ($t.Bad.Count.ToString() + ' of ' + (Get-Count $t.Count $t.Unit)) $t.Bad (Get-Expected $name '2') }
            } catch {
                Write-Step 'Step 2 semantic' $false 'the instance could not be read' @($_.Exception.Message) (Get-Expected $name '2')
            }
        }
        if ($script:instanceOk) { $valid++ }
    }
    Write-Rule
    # which validity the count is about: both steps, or the step of this run
    $n = Get-Count $files.Count 'instance'
    $bad = ($files.Count - $valid).ToString() + ' invalid.'
    if ($Step -eq 'all') { $sum = $n + ': ' + $valid + ' valid in both steps, ' + $bad }
    else { $sum = $n + ' checked in step ' + $Step + ': ' + $valid + ' valid, ' + $bad }
    if ($script:mismatch -gt 0) {
        Write-Line 'Result' $sum 'Red'
        if ($script:mismatch -eq 1) { $t = '1 result differs from what its file name states' } else { $t = $script:mismatch.ToString() + ' results differ from what the file names state' }
        Write-Line '' ($t + ' - see NOT AS EXPECTED above.') 'Red'
    } elseif ($script:matched -gt 0) {
        Write-Line 'Result' $sum 'Green'
        Write-Line '' 'All results are as expected from the file names.' 'Green'
    } else { Write-Line 'Result' $sum }
} catch {
    Write-Host ''
    Write-Host ('  Error: ' + $_.Exception.Message) -ForegroundColor Red
} finally {
    Write-Host ''
    Read-Host '  Press Enter to close'
}
