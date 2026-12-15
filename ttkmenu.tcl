# ttkmenu.tcl -- Themed context menus backed by Tk menu widgets.
package require Tcl 9.0-
package require Tk 9.0-
package require argparse

namespace eval ::ttkmenu {
    namespace export popup posted unpost refresh
    variable Session {}
    variable Serial 0
    variable _ruff_ns_opts {
        -heading {ttkmenu}
        -includeprivate false
    }
    variable _ruff_preamble {
        ## Quick start
        Create a regular Tk menu and pass it to [popup] with root coordinates.

        ```tcl
        package require ttkmenu
        menu .actions -tearoff 0
        .actions add command -label Refresh -command {puts Refresh}
        .actions add checkbutton -label Grid -variable ::gridVisible
        bind . <Button-3> {::ttkmenu::popup .actions %X %Y}
        ```

        ## Ownership and lifetime
        The caller owns the menu, images, variables and commands. The presenter owns only the temporary
        windows, bindings and timers. One popup tree can be active in an interpreter. Opening a new one
        dismisses the previous tree. Use [posted] to query the root model and [unpost] to dismiss it.

        ## Appearance
        Styles are looked up at posting time. Configure TPopupMenu or pass a derived style to [popup].
        Use [refresh] to read changes made while the popup is open. A theme change refreshes the popup
        automatically. Style dimensions are Tk distances. The default padding and indicator sizes follow
        the menu font.

        | Style option           | Default source                   | Purpose                         |
        |------------------------|----------------------------------|---------------------------------|
        | `-background`          | TFrame background                | Menu surface                    |
        | `-foreground`          | TLabel foreground                | Ordinary labels and indicators  |
        | `-activebackground`    | Treeview selection background    | Highlighted row                 |
        | `-activeforeground`    | Treeview selection foreground    | Highlighted label and indicator |
        | `-disabledforeground`  | Disabled TLabel foreground       | Flat disabled text              |
        | `-bordercolor`         | TFrame border or disabled text   | One-pixel outer border          |
        | `-separatorcolor`      | Border color                     | Horizontal separators           |
        | `-font`                | Menu font                        | Label and accelerator font      |
        | `-xpadding`            | Font size                        | Horizontal spacing              |
        | `-ypadding`            | Font size                        | Vertical spacing                |

        ## Events
        The original menu receives `<<MenuSelect>>` after its active index changes. Read it with
        `$menu index active`. Closing clears that index. The root receives `<<TtkmenuUnposted>>` after
        grab and focus restoration, before command invocation. A destroyed model cannot receive events.
        Use the close callback for guaranteed cleanup. The original menu stays unmapped, so bindings on
        its physical Map or Unmap events require adaptation.

        ## Navigation
        Up and Down wrap over enabled rows. Home and End select the first and last available rows.
        Right opens a submenu. Left and Escape return to the parent, and Escape at the root dismisses
        the menu. Return and Space invoke the active row. Underlined mnemonics and initial letters
        support keyboard selection. Use the wheel or Page Up and Page Down in tall menus.
    }
}

### Public commands

proc ::ttkmenu::popup {args} {
    # Displays a themed view of an existing Tk menu.
    #  menu - Tk menu pathname. The presenter never posts it natively.
    #  x - Horizontal root coordinate in pixels.
    #  y - Vertical root coordinate in pixels.
    #  -style - Style to look up. Defaults to TPopupMenu.
    #  -delay - Hover delay for cascading menus in milliseconds, default 200.
    #  -bounds - Optional work area as a list of left, top, width and height in pixels.
    #  -wait - Boolean or auto. Auto waits on Windows and returns immediately elsewhere.
    #  -onclose - Command prefix called once with the root menu path and the dismissal reason.
    # Returns: The root menu path, or the empty string for an empty menu.
    # Synopsis: menu x y ?-style name? ?-delay ms? ?-bounds rectangle? ?-wait mode? ?-onclose prefix?
    variable Session
    variable Serial
    argparse -pfirst -help {Display a themed context menu} {
        {menu -help {Existing Tk menu}}
        {x -type integer -help {Root X coordinate}}
        {y -type integer -help {Root Y coordinate}}
        {-style= -default TPopupMenu -help {Menu style name}}
        {-delay= -type integer -default 200 -help {Cascade delay in milliseconds}}
        {-bounds= -default {} -help {Work area as left top width height}}
        {-wait= -default auto -help {Wait for dismissal: auto or boolean}}
        {-onclose= -default {} -help {Command prefix receiving menu and reason}}
    }
    if {![winfo exists $menu] || [winfo class $menu] ne {Menu}} {
        return -code error "expected a Tk menu, got \"$menu\""
    }
    if {$delay < 0} {
        return -code error {-delay must be nonnegative}
    }
    if {$wait eq {auto}} {
        set wait [expr {[tk windowingsystem] eq {win32}}]
    } elseif {![string is boolean -strict $wait]} {
        return -code error "-wait must be auto or a boolean"
    }
    if {![llength $bounds]} {
        set bounds [list [winfo vrootx $menu] [winfo vrooty $menu] [winfo vrootwidth $menu] [winfo vrootheight $menu]]
    }
    if {[llength $bounds] != 4 || ![string is integer -strict [lindex $bounds 0]] ||\
                ![string is integer -strict [lindex $bounds 1]] || ![string is integer -strict [lindex $bounds 2]] ||\
                ![string is integer -strict [lindex $bounds 3]] || [lindex $bounds 2] < 8 || [lindex $bounds 3] < 8} {
        return -code error "-bounds requires integer left top width height with both dimensions at least 8"
    }
    llength $onclose
    if {$Session ne {}} {
        $Session close replace
        if {$Session ne {}} {
            return [posted]
        }
    }
    while {[winfo exists .ttkmenu[incr Serial]]} {
        # Skip window names already owned by the application.
    }
    set session [::ttkmenu::private::Presenter new $menu .ttkmenu$Serial $style $delay $bounds $onclose]
    set Session $session
    try {
        set window [$session start $x $y]
    } on error {message options} {
        if {$Session eq $session} {
            $session close error
        }
        return -options $options $message
    }
    if {$window eq {}} {
        return {}
    }
    if {$wait && [winfo exists $window]} {
        tkwait window $window
    }
    return $menu
}

proc ::ttkmenu::posted {} {
    # Queries the current popup.
    # Returns: Root menu pathname or an empty string.
    variable Session
    if {$Session ne {}} {
        return [$Session root]
    }
    return {}
}

proc ::ttkmenu::unpost {} {
    # Dismisses the active popup and its cascades. Safe to call repeatedly.
    # Returns: Nothing.
    variable Session
    if {$Session ne {}} {
        $Session close cancel
    }
    return
}

proc ::ttkmenu::refresh {} {
    # Rereads the visible model after external entry or variable changes. Closes cascades.
    # The root postcommand runs only at posting time.
    # Returns: Nothing.
    variable Session
    if {$Session ne {}} {
        $Session refresh
    }
    return
}

namespace eval ::ttkmenu::private {}

### Menu model

proc ::ttkmenu::private::ReadRows {menu} {
    # Copies presentation data while retaining the actual Tk index for invocation.
    set rows {}
    set last [$menu index end]
    if {$last in {{} none}} {
        return {}
    }
    for {set index 0} {$index <= $last} {incr index} {
        set type [$menu type $index]
        if {$type eq {tearoff}} {
            continue
        }
        set row [dict create index $index type $type enabled 0 selected 0]
        if {$type ne {separator}} {
            foreach spec [$menu entryconfigure $index] {
                if {[llength $spec] == 5} {
                    dict set row [lindex $spec 0] [lindex $spec end]
                }
            }
            dict set row enabled [expr {[dict get $row -state] ne {disabled}}]
            if {$type in {checkbutton radiobutton}} {
                set var [dict get $row -variable]
                set value [dict get $row [expr {$type eq {checkbutton} ? {-onvalue} : {-value}}]]
                if {[uplevel #0 [list info exists $var]] && [uplevel #0 [list set $var]] eq $value} {
                    dict set row selected 1
                    if {[dict get $row -selectimage] ne {}} {
                        dict set row -image [dict get $row -selectimage]
                    }
                }
            }
        }
        lappend rows $row
    }
    return $rows
}

proc ::ttkmenu::private::Palette {style menu} {
    # Resolve colors and size metrics against the currently selected ttk theme.
    set bg [ttk::style lookup TFrame -background {} [$menu cget -background]]
    set fg [ttk::style lookup TLabel -foreground {} [$menu cget -foreground]]
    set disabled [ttk::style lookup TLabel -foreground disabled #888888]
    set border [ttk::style lookup TFrame -bordercolor {} $disabled]
    set font [$menu cget -font]
    set current $style
    while {$current ne {}} {
        set defined [ttk::style configure $current -font]
        if {$defined ne {}} {
            set font $defined
            break
        }
        set current [join [lrange [split $current .] 1 end] .]
    }
    set unit [font metrics $font -linespace]
    set palette [dict create font $font unit $unit]
    foreach {key fallback} [list background $bg foreground $fg disabledforeground $disabled\
                                    activebackground [ttk::style lookup Treeview -background selected #356893]\
                                    activeforeground [ttk::style lookup Treeview -foreground selected white]\
                                    bordercolor $border xpadding [expr {max(4,$unit/2)}]\
                                    ypadding [expr {max(2,$unit/4)}]] {
        set color [ttk::style lookup $style -$key {} $fallback]
        if {$key in {xpadding ypadding}} {
            set color [expr {max(0,[winfo pixels $menu $color])}]
        }
        dict set palette $key $color
    }
    dict set palette separatorcolor [ttk::style lookup $style -separatorcolor {} [dict get $palette bordercolor]]
    # Accept ordinary ttk state maps as well as dedicated color options.
    foreach {key field state} {activebackground -background active activeforeground -foreground active\
                                       disabledforeground -foreground disabled} {
        set current $style
        while {$current ne {}} {
            set map [ttk::style map $current $field]
            if {$map ne {}} {
                foreach {spec color} $map {
                    if {$spec eq $state} {
                        dict set palette $key $color
                        break
                    }
                }
                break
            }
            set current [join [lrange [split $current .] 1 end] .]
        }
    }
    return $palette
}

### Popup surface

proc ::ttkmenu::private::Measure {rows palette bounds} {
    # Align indicators, icons, labels, accelerators and cascade chevrons across all rows.
    dict with palette {}
    set top 0
    set iconWidth 0
    set labelWidth 0
    set keyWidth 0
    set arrowWidth 0
    set measured {}
    foreach row $rows {
        dict set row top $top
        if {[dict get $row type] eq {separator}} {
            incr top [expr {2*$ypadding+1}]
        } else {
            set face [dict get $row -font]
            if {$face eq {}} {
                set face $font
            }
            dict set row face $face
            set height [expr {max($unit,[font metrics $face -linespace])}]
            set image [dict get $row -image]
            if {$image ne {}} {
                set iconWidth [expr {max($iconWidth,[image width $image]+$xpadding)}]
                set height [expr {max($height,[image height $image])}]
            } elseif {[dict get $row -bitmap] ne {}} {
                set iconWidth [expr {max($iconWidth,$unit+$xpadding)}]
            }
            if {[dict get $row type] eq "cascade"} {
                set arrowWidth $unit
            }
            set labelWidth [expr {max($labelWidth,[font measure $face [dict get $row -label]])}]
            set key [dict get $row -accelerator]
            if {$key ne {}} {
                set keyWidth [expr {max($keyWidth,[font measure $face $key]+2*$xpadding)}]
            }
            incr top [expr {$height+2*$ypadding}]
        }
        dict set row bottom $top
        lappend measured $row
    }
    set labelX [expr {$unit+2*$xpadding+$iconWidth}]
    set width [expr {min([lindex $bounds 2]-2,$labelX+$labelWidth+$keyWidth+$arrowWidth+2*$xpadding)}]
    set height [expr {min([lindex $bounds 3]-2,$top)}]
    set keyX [expr {$width-$xpadding-$arrowWidth}]
    return [dict create rows $measured width $width height $height total $top labelX $labelX keyX $keyX\
                    labelSpace [expr {$keyX-$keyWidth-$labelX}] palette $palette active -1]
}

proc ::ttkmenu::private::Fit {face text space} {
    # Ellipsize labels when the work area is narrower than the requested menu.
    if {[font measure $face $text] <= $space} {
        return $text
    }
    set lo 0
    set hi [string length $text]
    while {$lo < $hi} {
        set mid [expr {($lo+$hi)/2}]
        if {[font measure $face "[string range $text 0 $mid]…"] <= $space} {
            set lo [expr {$mid+1}]
        } else {
            set hi $mid
        }
    }
    return "[string range $text 0 $lo-1]…"
}

proc ::ttkmenu::private::PaintRow {view number} {
    # Redraw one row. Disabled labels use one flat color on every window system.
    dict with view {}
    dict with palette {}
    set c $window.c
    set row [lindex $rows $number]
    set tag row$number
    $c delete $tag
    set top [dict get $row top]
    set bottom [dict get $row bottom]
    set y [expr {($top+$bottom)/2}]
    set type [dict get $row type]
    if {$type eq {separator}} {
        $c create line $xpadding $y [expr {$width-$xpadding}] $y -fill $separatorcolor -tags $tag
        return
    }
    set fg $foreground
    set bg $background
    if {![dict get $row enabled]} {
        set fg $disabledforeground
    } elseif {$active == $number} {
        set fg $activeforeground
        set bg $activebackground
    }
    $c create rectangle 0 $top $width $bottom -outline {} -fill $bg -tags $tag
    set x [expr {$xpadding+$unit/2}]
    set r [expr {max(3,$unit/4)}]
    set stroke [expr {max(1,round($unit/10.0))}]
    if {[dict get $row selected] && [dict get $row -indicatoron]} {
        if {$type eq {checkbutton}} {
            $c create line [expr {$x-$r}] $y [expr {$x-$r/4}] [expr {$y+$r}] [expr {$x+$r}]\
                    [expr {$y-$r}] -fill $fg -width $stroke -joinstyle round -tags $tag
        } else {
            $c create oval [expr {$x-$r}] [expr {$y-$r}] [expr {$x+$r}] [expr {$y+$r}] -fill $fg -outline {} -tags $tag
        }
    }
    if {[dict get $row -image] ne {}} {
        $c create image [expr {$labelX-$xpadding}] $y -anchor e -image [dict get $row -image] -tags $tag
    } elseif {[dict get $row -bitmap] ne {}} {
        $c create bitmap [expr {$labelX-$xpadding}] $y -anchor e -bitmap [dict get $row -bitmap] -foreground $fg\
                -tags $tag
    }
    set face [dict get $row face]
    set label [::ttkmenu::private::Fit $face [dict get $row -label] $labelSpace]
    $c create text $labelX $y -anchor w -text $label -font $face -fill $fg -tags $tag
    set u [dict get $row -underline]
    if {$u ne {} && $u >= 0 && $u < [string length $label]} {
        set start [expr {$labelX+[font measure $face [string range $label 0 $u-1]]}]
        set base [expr {$y+[font metrics $face -ascent]-[font metrics $face -linespace]/2+1}]
        $c create line $start $base [expr {$start+[font measure $face [string index $label $u]]}] $base -fill $fg\
                -tags $tag
    }
    $c create text $keyX $y -anchor e -text [dict get $row -accelerator] -font $face -fill $fg -tags $tag
    if {$type eq {cascade}} {
        set x [expr {$width-$xpadding-$unit/2}]
        $c create line [expr {$x-$r/2}] [expr {$y-$r}] [expr {$x+$r/2}] $y [expr {$x-$r/2}] [expr {$y+$r}]\
                -width $stroke -fill $fg -joinstyle round -tags $tag
    }
}

oo::class create ::ttkmenu::private::Presenter {
    variable Root Window Style Delay Bounds OnClose Stack Tag Timer RefreshTimer Previous Focus GrabMode Closing
    variable Origin Armed SwitchTimer

    constructor {menu window style delay bounds onclose} {
        set Root $menu
        set Window $window
        set Style $style
        set Delay $delay
        set Bounds $bounds
        set OnClose $onclose
        set Stack {}
        set Tag Ttkmenu[namespace tail [self]]
        set Timer {}
        set RefreshTimer {}
        set Previous {}
        set Focus {}
        set Closing 0
        set Armed 0
        set SwitchTimer {}
    }

    method root {} {
        # Returns: The caller-owned root menu.
        return $Root
    }

    method start {x y} {
        # Map the root popup, then acquire the keyboard and a local grab.
        set Origin [list $x $y]
        if {![my Open $Root $x $y]} {
            if {!$Closing} {
                my close empty
            }
            return {}
        }
        set Focus [focus -displayof $Window]
        set Previous [grab current $Window]
        if {$Previous ne {}} {
            set GrabMode [grab status $Previous]
        }
        bind $Tag <Destroy> [namespace code {my ModelGone %W}]
        update idletasks
        if {$Closing || ![winfo exists $Window]} {
            return {}
        }
        grab set $Window
        focus -force $Window.c
        return $Window
    }

    method close {reason} {
        # Dismiss all levels and restore application input before invoking user code.
        if {$Closing} {
            return
        }
        set Closing 1
        set ::ttkmenu::Session {}
        after cancel $Timer
        after cancel $RefreshTimer
        after cancel $SwitchTimer
        bind $Tag <Destroy> {}
        if {[winfo exists $Window] && [grab current $Window] eq $Window} {
            grab release $Window
        }
        if {$Previous ne {} && [winfo exists $Previous] && [winfo viewable $Previous] &&\
                    [grab current $Previous] eq {}} {
            if {$GrabMode eq {global}} {
                catch {grab set -global $Previous}
            } else {
                catch {grab set $Previous}
            }
        }
        if {$reason ne {focus} && $Focus ne {} && [winfo exists $Focus] && [winfo viewable $Focus]} {
            focus $Focus
        }
        my Trim 0
        try {
            if {[winfo exists $Root]} {
                event generate $Root <<TtkmenuUnposted>> -data $reason
            }
            if {[llength $OnClose]} {
                uplevel #0 [list {*}$OnClose $Root $reason]
            }
        } finally {
            my destroy
        }
    }

    method refresh {} {
        # Remeasure the current model without calling its postcommand again.
        after cancel $RefreshTimer
        set RefreshTimer {}
        if {$Closing || ![llength $Stack]} {
            return
        }
        my Trim 1
        my Select 0 -1
        if {$Closing} {
            return
        }
        try {
            set visible [my Layout $Root $Window 0 {*}$Origin]
        } on error {message options} {
            if {!$Closing} {
                my close error
            }
            return -options $options $message
        }
        if {!$visible} {
            my close empty
        }
    }

    ### Window management

    method Open {menu x y} {
        # Run a model's postcommand just before measuring it. Reject recursive cascades.
        if {![winfo exists $menu] || [winfo class $menu] ne {Menu}} {
            return 0
        }
        foreach view $Stack {
            if {[dict get $view menu] eq $menu} {
                return 0
            }
        }
        set depth [llength $Stack]
        # Native menus on Windows can lack a Tk window ID until first use.
        # Realize the event target without posting or mapping the menu.
        winfo id $menu
        set pre [$menu cget -postcommand]
        if {$pre ne {}} {
            uplevel #0 $pre
        }
        if {$Closing || ![winfo exists $menu] || [llength $Stack] != $depth} {
            return 0
        }
        set window $Window[string repeat .sub $depth]
        try {
            if {![my Layout $menu $window $depth $x $y]} {
                return 0
            }
        } on error {message options} {
            if {[llength $Stack] <= $depth} {
                destroy $window
            }
            return -options $options $message
        }
        bindtags $menu [linsert [bindtags $menu] 0 $Tag]
        return 1
    }

    method Layout {menu window depth x y} {
        # Fit a popup to the work area. Open a cascade to the left when necessary.
        set rows [::ttkmenu::private::ReadRows $menu]
        if {![llength $rows]} {
            return 0
        }
        set view [::ttkmenu::private::Measure $rows [::ttkmenu::private::Palette $Style $menu] $Bounds]
        dict set view window $window
        dict set view menu $menu
        set width [dict get $view width]
        set height [dict get $view height]
        lassign $Bounds left top bw bh
        if {$depth && $x+$width+2 > $left+$bw} {
            set parent [dict get [lindex $Stack end] window]
            set x [expr {[winfo rootx $parent]-$width-2}]
        }
        set x [expr {max($left,min($x,$left+$bw-$width-2))}]
        set y [expr {max($top,min($y,$top+$bh-$height-2))}]
        if {![winfo exists $window]} {
            toplevel $window -class Ttkmenu -borderwidth 0 -highlightthickness 0
            wm withdraw $window
            wm overrideredirect $window 1
            catch {wm attributes $window -type popup_menu}
            set owner [winfo toplevel [winfo parent $Root]]
            if {[winfo viewable $owner]} {
                wm transient $window $owner
            }
            canvas $window.c -highlightthickness 0 -borderwidth 0 -takefocus 0 -yscrollincrement 1
            pack $window.c -padx 1 -pady 1 -fill both -expand 1
            my Bind $window $depth
        }
        $window configure -background [dict get $view palette bordercolor]
        $window.c configure -width $width -height $height -background [dict get $view palette background]\
                -scrollregion [list 0 0 $width [dict get $view total]]
        $window.c delete all
        $window.c yview moveto 0
        wm geometry $window [expr {$width+2}]x[expr {$height+2}]+$x+$y
        $menu activate none
        lset Stack $depth $view
        for {set i 0} {$i < [llength $rows]} {incr i} {
            ::ttkmenu::private::PaintRow $view $i
        }
        wm deiconify $window
        raise $window
        return 1
    }

    method Trim {count} {
        # Tear down descendants from the leaf upwards and release their model bindings.
        after cancel $Timer
        after cancel $SwitchTimer
        set Timer {}
        set SwitchTimer {}
        while {[llength $Stack] > $count} {
            set view [lindex $Stack end]
            set Stack [lrange $Stack 0 end-1]
            set menu [dict get $view menu]
            if {[winfo exists $menu]} {
                bindtags $menu [lsearch -all -inline -not -exact [bindtags $menu] $Tag]
                if {[$menu index active] ni {{} none}} {
                    $menu activate none
                    event generate $menu <<MenuSelect>>
                }
            }
            destroy [dict get $view window]
        }
    }

    method ModelGone {widget} {
        # A destroyed menu invalidates its visible branch.
        set depth 0
        foreach view $Stack {
            if {[dict get $view menu] eq $widget} {
                if {$depth == 0} {
                    my close destroy
                } else {
                    my Trim $depth
                }
                return
            }
            incr depth
        }
    }

    ### Mouse, keyboard and focus bindings

    method Bind {window depth} {
        # Each child toplevel belongs to the root grab's widget hierarchy.
        bind $window.c <Leave> [namespace code {my Pointer motion %X %Y}]
        bind $window <Motion> [namespace code {my Pointer motion %X %Y}]
        bind $window <ButtonPress-1> [namespace code {my Pointer press %X %Y}]
        bind $window <ButtonRelease-1> [namespace code {my Pointer release %X %Y}]
        bind $window <ButtonPress-3> [namespace code {my Pointer press %X %Y}]
        bind $window <ButtonRelease-3> [namespace code {my Pointer release %X %Y}]
        bind $window <MouseWheel> [namespace code [list my Wheel $depth %D]]
        if {[tk windowingsystem] eq "x11"} {
            bind $window <Button-4> [namespace code [list my Wheel $depth 120]]
            bind $window <Button-5> [namespace code [list my Wheel $depth -120]]
        }
        if {!$depth} {
            bind $window <KeyPress> "[namespace code {my Key %K %A}]; break"
            bind $window <Destroy> [namespace code {my SurfaceGone %W}]
            bind $window <FocusOut> [namespace code {my LostFocus %d}]
            bind $window <<ThemeChanged>> [namespace code {my ScheduleRefresh %W}]
        }
    }

    method SurfaceGone {widget} {
        # Cope with an externally destroyed popup.
        if {!$Closing && $widget eq $Window} {
            my close destroy
        }
    }

    method LostFocus {detail} {
        # Close on application deactivation or a focus transfer to another widget.
        if {!$Closing && $detail ni {NotifyInferior NotifyPointer NotifyPointerRoot} && [focus] ne "$Window.c" &&\
                    [focus] ne $Window} {
            my close focus
        }
    }

    method ScheduleRefresh {widget} {
        # Coalesce theme notifications from Tk.
        if {!$Closing && $widget eq $Window && $RefreshTimer eq {}} {
            set RefreshTimer [after idle [namespace code {my refresh}]]
        }
    }

    method Select {depth number} {
        # Mirror hover on the source menu and notify existing preview bindings.
        set view [lindex $Stack $depth]
        set old [dict get $view active]
        if {$number == $old} {
            return
        }
        my Trim [expr {$depth+1}]
        set menu [dict get $view menu]
        dict set view active $number
        lset Stack $depth $view
        if {$old >= 0} {
            ::ttkmenu::private::PaintRow $view $old
        }
        if {$number < 0} {
            $menu activate none
        } else {
            set row [lindex [dict get $view rows] $number]
            $menu activate [dict get $row index]
            ::ttkmenu::private::PaintRow $view $number
        }
        event generate $menu <<MenuSelect>>
    }

    method Cascade {depth number keyboard} {
        # Open the selected child model and optionally focus its first enabled entry.
        set Timer {}
        if {$Closing || $depth >= [llength $Stack]} {
            return
        }
        set view [lindex $Stack $depth]
        if {[dict get $view active] != $number || $number < 0} {
            return
        }
        set row [lindex [dict get $view rows] $number]
        if {[dict get $row type] ne {cascade}} {
            return
        }
        set window [dict get $view window]
        set x [expr {[winfo rootx $window]+[winfo width $window]}]
        set y [expr {[winfo rooty $window]+[dict get $row top]-int([$window.c canvasy 0])}]
        if {$depth+1 == [llength $Stack]} {
            try {
                if {![my Open [dict get $row -menu] $x $y]} {
                    return
                }
            } on error {message options} {
                if {!$Closing} {
                    my close error
                }
                return -options $options $message
            }
        }
        if {$keyboard && !$Closing} {
            my Move Home
        }
    }

    method Invoke {depth number keyboard} {
        # Delegate check/radio updates and commands to Tk after releasing the grab.
        set view [lindex $Stack $depth]
        if {$number < 0} {
            return
        }
        set row [lindex [dict get $view rows] $number]
        if {![dict get $row enabled]} {
            return
        }
        after cancel $Timer
        if {[dict get $row type] eq {cascade}} {
            my Cascade $depth $number $keyboard
            return
        }
        set menu [dict get $view menu]
        set index [dict get $row index]
        my close invoke
        if {[winfo exists $menu] && [$menu index end] >= $index && [$menu type $index] eq [dict get $row type] &&\
                    [$menu entrycget $index -label] eq [dict get $row -label]} {
            $menu invoke $index
        }
    }

    method Hit {x y} {
        # Find a row by root coordinates, including events redirected by a grab.
        for {set depth [expr {[llength $Stack]-1}]} {$depth >= 0} {incr depth -1} {
            set view [lindex $Stack $depth]
            set c [dict get $view window].c
            set dx [expr {$x-[winfo rootx $c]}]
            set dy [expr {$y-[winfo rooty $c]}]
            if {$dx < 0 || $dy < 0 || $dx >= [winfo width $c] || $dy >= [winfo height $c]} {
                continue
            }
            set pos [$c canvasy $dy]
            set number 0
            foreach row [dict get $view rows] {
                if {$pos < [dict get $row bottom]} {
                    return [list $depth [expr {[dict get $row enabled] ? $number : -1}]]
                }
                incr number
            }
        }
        return {-1 -1}
    }

    method Pointer {action x y} {
        # Ignore the release of the posting button until the pointer has moved.
        if {$Closing || ![llength $Stack]} {
            return
        }
        if {$action eq {release} && !$Armed} {
            return
        }
        if {$action eq {press} || abs($x-[lindex $Origin 0])+abs($y-[lindex $Origin 1]) > 4} {
            set Armed 1
        }
        after cancel $SwitchTimer
        set SwitchTimer {}
        lassign [my Hit $x $y] depth number
        if {$depth < 0} {
            if {$action ne {motion}} {
                my close outside
            } else {
                after cancel $Timer
                set Timer {}
                # Keep the chain open when crossing a submenu border.
                my Select [expr {[llength $Stack]-1}] -1
            }
            return
        }
        set view [lindex $Stack $depth]
        if {$action eq {motion} && $depth+1 < [llength $Stack] && [dict get $view active] != $number} {
            # Allow diagonal travel across adjacent entries into an open child.
            set SwitchTimer [after 160 [namespace code [list my Pointer settle $x $y]]]
            return
        }
        set row [lindex [dict get $view rows] $number]
        my Select $depth $number
        if {$Closing || $number < 0} {
            return
        }
        if {$action eq {release}} {
            set Armed 0
            my Invoke $depth $number 0
        } elseif {[dict get $row type] eq {cascade} && $depth+1 == [llength $Stack] && $Timer eq {}} {
            set Timer [after $Delay [namespace code [list my Cascade $depth $number 0]]]
        }
    }

    method Wheel {depth delta} {
        # Scroll oversized menus in row-sized increments and close stale cascades.
        set view [lindex $Stack $depth]
        if {[dict get $view total] <= [dict get $view height] || !$delta} {
            return
        }
        my Select $depth -1
        set step [expr {[dict get $view palette unit]+2*[dict get $view palette ypadding]}]
        [dict get $view window].c yview scroll [expr {$delta > 0 ? -$step : $step}] units
    }

    method Move {key} {
        # Move within the deepest popup, skipping disabled entries and separators.
        set depth [expr {[llength $Stack]-1}]
        set view [lindex $Stack end]
        set rows [dict get $view rows]
        set n [llength $rows]
        set idx [dict get $view active]
        set delta [expr {$key in {Up End Prior} ? -1 : 1}]
        if {$key eq {Home}} {
            [dict get $view window].c yview moveto 0
        } elseif {$key eq {End}} {
            [dict get $view window].c yview moveto 1
        }
        if {$key in {Home End} || $idx == -1} {
            set idx [expr {$delta > 0 ? -1 : 0}]
        }
        if {$key in {Prior Next}} {
            set limit [expr {max(1,[dict get $view height]/([dict get $view palette unit]+\
                                                                    2*[dict get $view palette ypadding]))}]
            set idx [expr {max(-1,min($n,$idx+$delta*($limit-1)))}]
            if {$idx >= $n-1 && $delta > 0} {
                my Move End
                return
            }
            if {$idx <= 0 && $delta < 0} {
                my Move Home
                return
            }
        }
        for {set i 0} {$i < $n} {incr i} {
            set idx [expr {($idx+$delta+$n)%$n}]
            if {[dict get [lindex $rows $idx] enabled]} {
                my Reveal $depth $idx
                return
            }
        }
    }

    method Reveal {depth idx} {
        # Keep keyboard selection visible without moving the popup.
        set view [lindex $Stack $depth]
        set row [lindex [dict get $view rows] $idx]
        set c [dict get $view window].c
        set origin [$c canvasy 0]
        set bottom [expr {[dict get $row bottom]-[dict get $view height]}]
        if {[dict get $row top] < $origin} {
            $c yview moveto [expr {double([dict get $row top])/[dict get $view total]}]
        } elseif {$bottom > $origin} {
            $c yview moveto [expr {double($bottom)/[dict get $view total]}]
        }
        my Select $depth $idx
    }

    method Key {key char} {
        # Route navigation and mnemonic input to the deepest open model.
        after cancel $Timer
        after cancel $SwitchTimer
        set Timer {}
        set depth [expr {[llength $Stack]-1}]
        set view [lindex $Stack end]
        set idx [dict get $view active]
        switch -- $key {
            Escape -
            Left {
                if {$depth} {
                    my Trim $depth
                } elseif {$key eq {Escape}} {
                    my close cancel
                }
            }
            Up -
            Down -
            Home -
            End -
            Next -
            Prior {
                my Move $key
            }
            Right {
                my Cascade $depth $idx 1
            }
            Return -
            KP_Enter -
            space {
                my Invoke $depth $idx 1
            }
            default {
                if {[string is print -strict $char]} {
                    my Mnemonic $depth $view $char
                }
            }
        }
    }

    method Mnemonic {depth view char} {
        # Prefer an underlined mnemonic. Repeated initial letters cycle through matches.
        set rows [dict get $view rows]
        set match -1
        set n [llength $rows]
        for {set i 1} {$i <= $n} {incr i} {
            set idx [expr {([dict get $view active]+$i)%$n}]
            set row [lindex $rows $idx]
            if {![dict get $row enabled]} {
                continue
            }
            set label [dict get $row -label]
            set u [dict get $row -underline]
            if {$u ne {} && $u >= 0 && [string equal -nocase [string index $label $u] $char]} {
                my Reveal $depth $idx
                if {!$Closing} {
                    my Invoke $depth $idx 1
                }
                return
            }
            if {$match < 0 && [string equal -nocase [string index $label 0] $char]} {
                set match $idx
            }
        }
        if {$match >= 0} {
            my Reveal $depth $match
        }
    }
}

package provide ttkmenu 0.1
