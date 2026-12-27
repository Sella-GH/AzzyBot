#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'SiteLabel'

    function Get-LabelText
    {
        [OutputType([string[]])]
        [CmdletBinding()]
        param([string[]]$Lines, [string]$Extension = '.vue')

        return [string[]]@(Get-SiteLabel -Lines $Lines -Extension $Extension | ForEach-Object { $_.Text })
    }
}

Describe 'Test-SiteFile' {
    It 'gives <Expected> for <Path>' -ForEach @(
        @{ Path = 'components/Card.vue'; Expected = $true }
        @{ Path = 'index.html'; Expected = $true }
        @{ Path = 'locales/en-gb.json'; Expected = $true }
        @{ Path = 'locales/en_US.json'; Expected = $true }
        @{ Path = 'en.json'; Expected = $true }
        @{ Path = 'locales/messages.en.json'; Expected = $true }
        @{ Path = 'locales/en/pages.json'; Expected = $true }
        @{ Path = 'locales/de-de.json'; Expected = $false }
        @{ Path = 'locales/token.json'; Expected = $false }
        @{ Path = 'package.json'; Expected = $false }
        @{ Path = 'main.ts'; Expected = $false }
    ) {
        Test-SiteFile -RelativePath $Path | Should-Be $Expected
    }
}

Describe 'Get-SiteLabel' {
    It 'joins the text of a sentence with the elements inside it' {
        Get-LabelText '<p>Read the <a href="/x">privacy policy</a> <b>now</b>, please</p>' |
            Should-BeCollection @('Read the privacy policy now, please')
    }

    It 'gives elements side by side a label each' {
        Get-LabelText '<nav><a>Home</a> / <a>News feeds</a></nav>' | Should-BeCollection @('Home', '/', 'News feeds')
    }

    It 'puts a placeholder where a value or code stands' {
        Get-LabelText '<p>Version {{ version }} of <code>Some Tool</code></p>' | Should-BeCollection @('Version {} of {}')
    }

    It 'reads the strings of an expression' {
        $lines = @(
            '<b :title="open ? ''Close it'' : `Open ${name}`">'
            '{{ done ? "All done" : ''Not yet'' }}</b>'
        )
        Get-LabelText $lines | Should-BeCollection @('Close it', 'Open {}', 'All done', 'Not yet', '{}')
    }

    It 'decodes the escapes of a string' {
        $lines = '<b :title="''Download\nnow''" :alt="''It\''s \u0041 \x42 \u{1F600}''" />'
        Get-LabelText $lines | Should-BeCollection @('Download now', "It's A B $([char]::ConvertFromUtf32(0x1F600))")
    }

    It 'reads a string whose quotation marks are entities' {
        Get-LabelText '<b :title="&quot;Download now&quot;" :alt="open ? &#39;Close&#39; : &quot;&quot;" />' |
            Should-BeCollection @('Download now', 'Close')
    }

    It 'reads a string inside the value of a template string' {
        Get-LabelText '<b :title="`Total ${n > 1 ? `${n} items` : ''One item''} in ${ { a: 1 }.a }`" />' |
            Should-BeCollection @('Total {} in {}', '{} items', 'One item')
    }

    It 'names the line of each word of a string over several lines' {
        $lines = '<script>', 'const a = { title: `Download ${', '  name', '}', 'now \u0041`, label: "Send" }', '</script>', '<template></template>'
        $label = @(Get-SiteLabel -Lines $lines -Extension '.vue')
        @($label.Text) | Should-BeCollection @('Download {} now A', 'Send')
        @($label[0].Word.Line) | Should-BeCollection @(2, 2, 5, 5)
        $label[1].Word.Line | Should-Be 5
    }

    It 'reads an attribute without quotation marks, whose value may end with a slash' {
        Get-LabelText '<p title=Save><a href=/news/>Read it</a> now</p>' '.html' | Should-BeCollection @('Save', 'Read it now')
    }

    It 'reads the strings of v-text and not the name of a variable' {
        Get-LabelText '<b v-text="someText" /><b v-text="isOpen ? ''Open'' : someText" />' | Should-BeCollection @('Open')
    }

    It 'reads the attributes that show a text and no other' {
        $tag = '<UInput id="Some Id" label="A label" aria-label="A name" submit-text="Send" cancelText="Stop" placeholder="An example" name="Some Name" context="Some Text" />'
        Get-LabelText $tag | Should-BeCollection @('A label', 'A name', 'Send', 'Stop', 'An example')
    }

    It 'reads the members of the script of a component and none of a page' {
        $script = '<script>', 'const a = { title: ''The title'', submitLabel: "Send", other: ''No Label'' };', '</script>'
        Get-LabelText ($script + '<template>' + '</template>') | Should-BeCollection @('The title', 'Send')
        Get-LabelText $script '.html' | Should-BeCollection @()
    }

    It 'reads a member whose name stands in quotation marks, and no branch of a condition' {
        $lines = '<script>', 'const a = { "title": "The title", ''label'': ''A label'' }, b = c ? ''text'' : ''Some Value'' ', '</script>', '<template></template>'
        Get-LabelText $lines | Should-BeCollection @('The title', 'A label')
    }

    It 'ends an element of a page whose end tag is left out: <Line>' -ForEach @(
        @{ Line = '<p lang="de">Ein Text<p>One</p>'; Expected = 'One' }
        @{ Line = '<p lang="de">Ein <b>Text<div>One</div>'; Expected = 'One' }
        @{ Line = '<ul><li lang="de">Ein<ul><li>Text</ul><li>One</ul>'; Expected = 'One' }
        @{ Line = '<table><tr lang="de"><td>Ein<td>Text<tr><td>One</table>'; Expected = 'One' }
        @{ Line = '<select><option lang="de">Ein<option>One</select>'; Expected = 'One' }
    ) {
        Get-LabelText $Line '.html' | Should-BeCollection @($Expected)
    }

    It 'keeps the elements of a component as they are written' {
        Get-LabelText '<p lang="de">Ein <div>Text</div></p>' | Should-BeCollection @()
    }

    It 'reads the value of an input that is a button and of no other' {
        $lines = '<input type="submit" value="Save it"><input value=''Reset it'' type=reset>', '<input type="text" value="Some Name"><input value="Some Name">'
        Get-LabelText $lines '.html' | Should-BeCollection @('Save it', 'Reset it')
    }

    It 'reads the script of a component whose template is indented, or that has none' {
        $script = '<script>', 'export default { title: ''The title'' }', '</script>'
        Get-LabelText ($script + '  <template></template>') | Should-BeCollection @('The title')
        Get-LabelText $script | Should-BeCollection @('The title')
    }

    It 'reads on behind a regular expression with a quotation mark in it' {
        $lines = '<script>', 'const a = b.replace(/[''"`]/g, ""), c = { title: ''The title'' }', '</script>'
        Get-LabelText $lines | Should-BeCollection @('The title')
    }

    It 'leaves out a string without its second quotation mark' {
        Get-LabelText '<b :title="''" :alt="''Some Text" :label="''''" />' | Should-BeCollection @()
    }

    It 'names the line of the tag for an expression too' {
        (Get-SiteLabel -Lines '<button', '  class="a">', '  {{ ''Text'' }}', '</button>' -Extension '.vue')[0].AlsoLine | Should-Be 1
    }

    It 'reads no member in a comment or in a string of a script' {
        $lines = @(
            '<script>'
            "// title: 'Old Title', and it isn't the only one"
            "/* label: 'Old Label' */"
            'const address = ''https://example.com'', note = "title: ''Some Title''", b = { title: ''The title'' };'
            '</script>'
            '<template><p>{{ /* ''Old Text'' */ ''The text'' }}</p></template>'
        )
        Get-LabelText $lines | Should-BeCollection @('The title', 'The text', '{}')
    }

    It 'reads English again inside an element that keeps its form' {
        $lines = '<div lang="de"><p>Ein Text</p><button lang="en">Save</button></div><p translate="no">A Name <b translate="yes">One</b></p>'
        Get-LabelText $lines | Should-BeCollection @('Save', 'One')
        Get-LabelText '<p>Say <b><i lang="de">Hallo <b lang="en">or hello</b></i></b> now</p>' | Should-BeCollection @('or hello', 'Say {} now')
    }

    It 'leaves out <Name>' -ForEach @(
        @{ Name = 'a comment'; Line = '<!-- <p>Some Text</p> -->' }
        @{ Name = 'a style'; Line = '<style>p { content: "Some Text" }</style>' }
        @{ Name = 'an element with translate="no" and what is in it'; Line = '<div translate="no" title="Some Text"><p>Some Text</p></div>' }
        @{ Name = 'an element in another language'; Line = '<p lang="de">Ein Text</p>' }
        @{ Name = 'translate=no without quotation marks'; Line = '<p translate=no>Some Text</p>' }
        @{ Name = 'another language without quotation marks'; Line = '<p lang=de>Ein Text</p>' }
        @{ Name = 'a block of a component with translations'; Line = '<i18n lang="json">{ "de": { "title": "Ein Text" } }</i18n>' }
        @{ Name = 'code'; Line = '<pre>Some Text</pre>' }
        @{ Name = 'an attribute in code'; Line = '<pre><b title="Some Code" :alt="''Some Code''">x</b></pre>' }
        @{ Name = 'an expression in code'; Line = '<pre>{{ ''Some Code'' }}<b>{{ ''Some Code'' }}</b></pre>' }
    ) {
        Get-LabelText $Line | Should-BeCollection @()
    }

    It 'reads a page in English and the text of an element that is never closed' {
        $lines = '<html lang="en-GB">', '<img src="a.png" alt="A cat">', '<p>One', '</html>'
        Get-LabelText $lines '.html' | Should-BeCollection @('A cat', 'One')
    }

    It 'names the line of each word and of the tag' {
        $lines = '<div>', '  <p', '    class="a">', '    One &amp; two', '    three', '  </p>', '</div>'
        $label = @(Get-SiteLabel -Lines $lines -Extension '.vue')
        $label.Count | Should-Be 1
        $label[0].Text | Should-BeString 'One & two three'
        $label[0].AlsoLine | Should-Be 2
        @($label[0].Word.Line) | Should-BeCollection @(4, 4, 4, 5)
        @($label[0].Word.Index) | Should-BeCollection @(0, 4, 6, 10)
    }

    It 'says whether the text may continue another one: <Line>' -ForEach @(
        @{ Line = '<h2>Text</h2>'; Expected = $false }
        @{ Line = '<h2><strong>Text</strong></h2>'; Expected = $false }
        @{ Line = '<button><Icon /> <a><span>Text</span></a></button>'; Expected = $false }
        @{ Line = '<button><i class="icon"></i><span>Text</span></button>'; Expected = $false }
        @{ Line = '<button> <Icon /> Text</button>'; Expected = $false }
        @{ Line = '<p>Text</p>'; Expected = $true }
        @{ Line = '<p><strong>Text</strong></p>'; Expected = $true }
        @{ Line = '<p title="Text"></p>'; Expected = $false }
        @{ Line = '<input placeholder="Text">'; Expected = $true }
        @{ Line = '<p :title="''Text''"></p>'; Expected = $false }
        @{ Line = '<p :title="isOpen ? ''Text'' : other"></p>'; Expected = $false }
        @{ Line = '<p :title="count + '' texts''"></p>'; Expected = $true }
        @{ Line = '<p :title="t(''text'')"></p>'; Expected = $true }
        @{ Line = '<p :title="mode === ''text'' ? one : other"></p>'; Expected = $true }
        @{ Line = '<input :placeholder="''Text''">'; Expected = $true }
    ) {
        (Get-SiteLabel -Lines $Line -Extension '.vue').OpenStart | Should-Be $Expected
    }

    It 'starts the text with an expression only when nothing stands beside it: <Line>' -ForEach @(
        @{ Line = '<button>{{ ''Text'' }}</button>'; Expected = $false }
        @{ Line = '<button><span>{{ isOpen ? ''Text'' : name }}</span></button>'; Expected = $false }
        @{ Line = '<button>Save {{ ''text'' }}</button>'; Expected = $true }
        @{ Line = '<p>{{ ''Text'' }}</p>'; Expected = $true }
    ) {
        @(Get-SiteLabel -Lines $Line -Extension '.vue')[0].OpenStart | Should-Be $Expected
    }

    It 'leaves the start open behind another text of the label' {
        $found = @(Get-SiteLabel -Lines '<label><div>Name</div> or more</label>' -Extension '.vue')
        @($found.Text) | Should-BeCollection @('Name', 'or more')
        $found[1].OpenStart | Should-Be $true
    }

    It 'leaves the start open when a button holds two elements with a text' {
        $found = @(Get-SiteLabel -Lines '<button><i>add</i><span>Save</span></button>' -Extension '.vue')
        @($found.OpenStart) | Should-BeCollection @($true, $true)
    }

    It 'counts no protected space as a word' {
        $label = Get-SiteLabel -Lines '<p>Download now', '&nbsp;</p>' -Extension '.vue'
        $label.Text | Should-BeString 'Download now'
        @($label.Word.Index) | Should-BeCollection @(0, 9)
    }

    It 'reads each text of a language file and no key' {
        $lines = '{', '  "$schema": "Some Address",', '  "nav": { "home": "Home", "say": "Say \"hi\"" },', '  "list": ["One", "Two"]', '}'
        $found = @(Get-SiteLabel -Lines $lines -Extension '.json')
        @($found.Name) | Should-BeCollection @('home', 'say', 'list', 'list')
        @($found.Text) | Should-BeCollection @('Home', 'Say "hi"', 'One', 'Two')
        @($found | ForEach-Object { $_.Word[0].Line }) | Should-BeCollection @(3, 3, 4, 4)
    }

    It 'gives nothing for an empty file' {
        Get-LabelText @() | Should-BeCollection @()
        Get-LabelText '' | Should-BeCollection @()
    }
}
