# Run with wish after installation or with TCLLIBPATH pointing to the build directory.
package require ttkmenu
wm title . {ttkmenu 0.2  •  Waveforms}
set dark 1
set grid 1
set width 2
set selected {0 2}
set hidden {}
set names {V(out) V(in) V(ref)}
set status {Right-click the plot for actions. Ctrl+click a curve to select it.}

proc Palette {} {
    global dark colors
    ttk::style configure Demo.TPopupMenu -indicatormode svg
    if {$dark} {
        set colors {#50c8f8 #f8b048 #68e880}
        .plot configure -background #292d33
        ttk::style configure Demo.TPopupMenu -background #373737 -foreground #ededed \
                -bordercolor #606060 -separatorcolor #535353 -disabledforeground #999999 \
                -activebackground #356893 -activeforeground white -xpadding 9 -ypadding 5
    } else {
        set colors {#1370bf #ae4800 #137746}
        .plot configure -background #ffffff
        ttk::style configure Demo.TPopupMenu -background #f5f6f7 -foreground #353b45 \
                -bordercolor #cdd3dd -separatorcolor #d9dee5 -disabledforeground #838b97 \
                -activebackground #3569a4 -activeforeground white -xpadding 9 -ypadding 5
    }
    if {$dark} {
        ttk::style configure Demo.TMenubar -background #464646 -foreground #ededed -activebackground #575757 \
                -activeforeground white -selectedbackground #356893 -selectedforeground white -bordercolor #606060
    } else {
        ttk::style configure Demo.TMenubar -background #f5f6f7 -foreground #353b45 -activebackground #e0e6ed \
                -activeforeground #353b45 -selectedbackground #3569a4 -selectedforeground white -bordercolor #cdd3dd
    }
    .menus refresh
    Draw
}

proc Draw {} {
    global colors dark width selected hidden names grid
    .plot delete all
    set w [winfo width .plot]
    set h [winfo height .plot]
    if {$grid} {
        set color [expr {$dark ? "#41464d" : "#e2e6ed"}]
        for {set x 20} {$x < $w} {incr x 50} {
            .plot create line $x 0 $x $h -fill $color
        }
        for {set y 40} {$y < $h} {incr y 40} {
            .plot create line 0 $y $w $y -fill $color
        }
    }
    for {set i 0} {$i < 3} {incr i} {
        if {$i in $hidden} {
            continue
        }
        set coords {}
        set color [lindex $colors $i]
        for {set x 0} {$x <= $w+2} {incr x 2} {
            lappend coords $x [expr {$h*(0.3+0.22*$i+0.14*sin(0.019*$x*(1+0.23*$i)+$i))}]
        }
        set active [expr {$i in $selected}]
        set label [lindex $names $i]
        if {$active} {
            append label " *"
        }
        .plot create line $coords -width [expr {$width+2*$active}] -fill $color -tags line$i
        .plot create text [expr {20+110*$i}] 20 -anchor w -text $label -font TkMenuFont -fill $color -tags line$i
        .plot bind line$i <Control-Button-1> [list Toggle $i]
    }
}

proc Toggle {i} {
    global selected
    if {$i in $selected} {
        set selected [lsearch -all -inline -not -exact $selected $i]
    } else {
        lappend selected $i
    }
    Draw
}

proc Prepare {} {
    global selected names hidden
    set n [llength $selected]
    .actions entryconfigure 0 -label "Selected waveforms ($n)"
    foreach {label enabled} [list Properties [expr {$n == 1}] {Compare pair} [expr {$n == 2}] \
            Hide $n {Clear selection} $n {Show all} [llength $hidden]] {
        .actions entryconfigure $label -state [expr {$enabled ? "normal" : "disabled"}]
    }
}

proc Describe {action} {
    global status names selected
    set status "$action  —  [join [lmap i $selected {lindex $names $i}] {, }]"
}

proc ShowMenu {x y} {
    ttkmenu::popup .actions $x $y -style Demo.TPopupMenu
}

canvas .plot -width 720 -height 360 -highlightthickness 0 -closeenough 5 -takefocus 1
ttk::label .status -textvariable ::status -padding 9
pack .status -side bottom -fill x
pack .plot -fill both -expand 1
menu .actions -tearoff 0 -postcommand Prepare
.actions add command -label {Selected waveforms} -state disabled
.actions add separator
.actions add command -label Properties -underline 0 -command {Describe Properties}
.actions add command -label {Compare pair} -command {Describe Compare}
.actions add command -label Hide -underline 0 -command {
    lappend ::hidden {*}$::selected
    set ::selected {}
    Draw
}
.actions add command -label {Show all} -command {set ::hidden {}; Draw}
.actions add command -label {Clear selection} -command {set ::selected {}; Draw}
.actions add separator
.actions add cascade -label {Line width} -menu [menu .actions.width -tearoff 0]
foreach n {1 2 3 4} {
    .actions.width add radiobutton -label "$n px" -variable ::width -value $n -command Draw
}
.actions add checkbutton -label Grid -variable ::grid -accelerator Ctrl+G -command Draw
.actions add checkbutton -label {Dark palette} -variable ::dark -command Palette
# Share the selection-dependent action menu with the right-click binding.
menu .main -tearoff 0
.main add cascade -label File -underline 0 -menu [menu .main.file -tearoff 0]
.main.file add command -label Exit -command {destroy .}
.main add cascade -label Waveforms -underline 0 -menu .actions
.main add cascade -label View -underline 0 -menu [menu .main.view -tearoff 0]
.main.view add checkbutton -label Grid -variable ::grid -accelerator Ctrl+G -command Draw
.main.view add checkbutton -label {Dark palette} -variable ::dark -command Palette
ttkmenu::menubar .menus -menu .main -style Demo.TMenubar -popupstyle Demo.TPopupMenu
pack .menus -side top -fill x -before .status

bind .plot <Configure> Draw
bind .plot <Button-3> {ShowMenu %X %Y}
bind . <Control-g> {.actions invoke Grid}
bind . <Shift-F10> {ShowMenu [expr {[winfo rootx .plot]+40}] [expr {[winfo rooty .plot]+40}]}
Palette
