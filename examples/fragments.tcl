# Run with wish9.0 or later. Open Properties or right-click the main window.
package require ttkmenu

namespace eval ::demo {
    variable fragments {}
    variable status {Right-click here or open Properties above.}

    proc addWaveform {menu name id} {
        # Build both representations from the same data. Duplicate names are allowed.
        variable fragments
        set prefix {Waveform · }
        set suffix " ($id)"
        set label "$prefix$name$suffix"
        $menu add command -label $label -underline [string length $prefix] \
                -command [list set ::demo::status "Selected $name ($id)"]
        dict set fragments $menu [$menu index end] [list [list $prefix] [list $name -weight bold] \
                [list $suffix -foreground secondary]]
    }

    proc styleLabel {menu index label} {
        # Unregistered entries, including the menubar heading, keep the ordinary style.
        variable fragments
        if {[dict exists $fragments $menu $index]} {
            return [dict get $fragments $menu $index]
        }
        return {}
    }
}

wm title . {Styled menu labels}
menu .main -tearoff 0
menu .properties -tearoff 0
.main add cascade -label Properties -underline 0 -menu .properties
::demo::addWaveform .properties V(out) line1
::demo::addWaveform .properties V(out) line2
::demo::addWaveform .properties {I(V1)} line3
.properties add separator
.properties add command -label Close -command {destroy .}

ttkmenu::menubar .bar -menu .main -labelcommand ::demo::styleLabel
ttk::label .hint -textvariable ::demo::status -padding 36
pack .bar -side top -fill x
pack .hint -fill both -expand 1
bind .hint <Button-3> {::ttkmenu::popup .properties %X %Y -labelcommand ::demo::styleLabel}
