# ttkmenu.tcl -- Themed context menus backed by Tk menu widgets.
package require Tcl 9.0-
package require Tk 9.0-
package require argparse

namespace eval ::ttkmenu {
    namespace export popup posted unpost refresh menubar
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
        windows, generated indicators, bindings and timers. One popup tree can be active in an interpreter. Opening a new one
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
        | `-secondaryforeground` | Foreground and background blend  | Secondary label fragments       |
        | `-activebackground`    | Treeview selection background    | Highlighted row                 |
        | `-activeforeground`    | Treeview selection foreground    | Highlighted label and indicator |
        | `-disabledforeground`  | Disabled TLabel foreground       | Flat disabled text              |
        | `-bordercolor`         | TFrame border or disabled text   | One-pixel outer border          |
        | `-separatorcolor`      | Border color                     | Horizontal separators           |
        | `-font`                | Menu font                        | Label and accelerator font      |
        | `-xpadding`            | Font size                        | Horizontal spacing              |
        | `-ypadding`            | Font size                        | Vertical spacing                |
        | `-indicatormode`       | `canvas`                         | Built-in drawing mode           |
        | `-indicatorsize`       | `auto`                           | Built-in indicator size         |
        | `-checkimage`          | Empty                            | Selected checkbutton image      |
        | `-radioimage`          | Empty                            | Selected radiobutton image      |
        | `-arrowimage`          | Empty                            | Submenu arrow image             |

        ### Styled label fragments
        Pass a Tcl command prefix to `-labelcommand` on [popup] or [menubar]. The prefix runs in
        global scope with three appended arguments, the current Tk menu path, its original numeric
        entry index and the literal entry label. A menubar uses the same prefix for its headings
        and dropdowns. Each cascade supplies its own menu path and indices.

        Return an empty list to use the ordinary label. Otherwise return a list of fragments,
        each a Tcl list of the form `text ?option value ...?`. The texts must concatenate to the
        exact label, including spaces. Use Tcl list construction for arbitrary names. The presenter
        treats the text literally and reports malformed fragments as layout errors.

        | Option        | Accepted values                       | Default            |
        |---------------|---------------------------------------|--------------------|
        | `-weight`     | `normal`, `bold`                      | Entry font         |
        | `-slant`      | `roman`, `italic`                     | Entry font         |
        | `-underline`  | Tcl boolean for the entire fragment   | Entry font         |
        | `-foreground` | `default`, `secondary` or a Tk color   | Normal foreground  |

        Font options inherit from the entry font or the resolved menu font. The secondary color
        defaults to two parts foreground and one part background. Set `-secondaryforeground` on the
        applicable style to override it. Active, posted and disabled colors take precedence over
        fragment colors. Font styling stays visible in these states.

        Keep the callback read-only. It runs once per non-separator, non-tearoff entry during each
        layout, after any popup postcommand. Pointer highlighting reuses the measured fragments.
        Refresh or reopen the menu to reflect changes. Tk indices, invocation, mnemonic positions
        and accelerator text remain tied to the model, including when the popup clips a label.

        ### Indicator images
        Set `-indicatormode` to `svg` for antialiased checkmarks, radio dots and submenu arrows. Both
        `canvas` and `svg` use the row foreground for normal, active and disabled entries. With `auto`,
        built-in indicators follow the menu font. A positive Tk distance sets the SVG square size or
        the reference size for canvas drawing. The same popup style applies to menubar dropdowns
        through `-popupstyle`.

        ```tcl
        ttk::style configure Plot.TPopupMenu -indicatormode svg -indicatorsize 16
        ```

        To replace individual indicators in either mode, supply Tk image names. For example, given
        three existing checkmark images, configure a default and map the other two by row state.

        ```tcl
        ttk::style configure Plot.TPopupMenu -checkimage $normal
        ttk::style map Plot.TPopupMenu -checkimage [list disabled $disabled active $active]
        ```

        Checkmarks and radio dots also carry the `selected` state. An empty or missing image falls
        back to the built-in indicator at layout time. Custom images retain their colors and dimensions.
        The popup reserves space for the largest state image so highlighting a row keeps labels aligned.
        Keep your images alive while in use. The presenter shares generated SVG photos across submenus
        and releases them on [refresh] or dismissal.

        An entry's `-indicatoron 0` hides its checkmark or dot. Its `-image` and `-selectimage` still
        occupy the separate entry image column.

        ## Menubars
        Create the heading model with a regular Tk menu. Pass the model to [menubar] and pack or grid
        the returned widget in any frame. Keep the original menus alive. The same submenu can also be
        passed to [popup]. A dropdown is asynchronous on all platforms.

        ```tcl
        menu .main -tearoff 0
        menu .main.file -tearoff 0
        .main.file add command -label Open -command {puts Open}
        .main add cascade -label File -underline 0 -menu .main.file
        .main add command -label Help -command {puts Help}
        ttkmenu::menubar .bar -menu .main
        pack .bar -side top -fill x
        ```

        Heading indices refer to the underlying menu. A hidden tearoff still contributes to numbering.
        Use an integer, label pattern, `end`, `active` or `none`. An empty result indicates no heading.
        Coordinates are local to the widget.

        | Widget command                 | Result or action                                               |
        |--------------------------------|----------------------------------------------------------------|
        | `configure`                    | Return a dictionary of options and values.                     |
        | `configure option`             | Return the current value, as for `cget option`.                |
        | `configure option value ...`   | Update options, dismiss this dropdown and rebuild the bar.     |
        | `refresh`                      | Reread the heading model and style, closing this dropdown.     |
        | `post index`                   | Open a cascade or invoke an enabled command.                   |
        | `unpost`                       | Leave this bar without dismissing another bar's menu.          |
        | `activate index`               | Highlight a heading without posting. Use `none` to clear.      |
        | `index index`                  | Return the numeric model index.                                |
        | `identify x y`                 | Return the index under the pointer, including disabled rows.   |
        | `bbox index`                   | Return the heading rectangle as x, y, width and height.        |

        Use the widget's `refresh` command after editing headings or configuring the style directly.
        A theme change rebuilds the headings automatically. The child menu's `-postcommand` runs each
        time its heading opens. To update entries in an open dropdown use [refresh].

        ### Heading styles
        The `-style` option selects TMenubar and `-popupstyle` selects TPopupMenu by default.
        TMenubar uses the same text, padding, font, separator and border options as the popup.
        Active colors apply to hover. The posted heading uses `-selectedbackground` and
        `-selectedforeground`, which default to the active colors.

        ### Heading navigation
        By default, click a heading to open the first dropdown. Set `-openonhover true` to open
        an enabled cascade after `-hoverdelay` milliseconds (default 250). A zero delay schedules
        opening on the next event loop turn. Moving within a heading keeps the original deadline.
        Leaving the heading cancels the request and clicking opens the dropdown immediately.
        If a heading has no entries after its postcommand, switching to it closes the dropdown
        and releases the grab. While the pointer stays on the bar, the next enabled cascade
        opens immediately, even if the first dropdown required a click.
        Hover never invokes a command or replaces a popup belonging to another bar or context menu.

        ```tcl
        .bar configure -openonhover true -hoverdelay 250
        ```

        Moving to another enabled cascade switches open dropdowns immediately in either mode.
        The separate `-delay` option controls nested submenus.
        Clicking the posted heading or outside the menu dismisses it. The previous dropdown receives
        `<<TtkmenuUnposted>>` with reason `switch` while the presenter retains its grab and focus.

        F10 enters or exits heading navigation. Alt plus an underlined letter opens its heading.
        Left and Right wrap over enabled headings. Down, Return or Space opens the active heading.
        Right opens a nested cascade first when one is selected. Left or Escape closes a nested
        cascade. Escape from a root dropdown returns to its heading. A second Escape restores focus.

        When a dropdown closes, the previous widget normally regains keyboard focus. If that widget
        is hidden or gone, the menubar's visible toplevel can receive focus before the popup is destroyed.
        This allows a menu command to show a previously hidden pane without losing keyboard input.

        Multiple bars can share a toplevel. Shortcuts prefer the bar whose parent most closely
        contains the focused widget. Creation order breaks ties. Set `-keyboard false` to opt an
        embedded bar out of toplevel shortcuts. Mouse access and dropdown navigation still work.

        ## Popup placement and hover timing

        Context menus open to the left or above the posting point when the usual direction would
        cross an edge and the opposite side fits. Cascades continue in the same direction as the
        parent until they need to change sides. A tall menubar dropdown scrolls on the side with
        more space, leaving its heading accessible.

        Both [popup] and [menubar] accept `-bounds {left top width height}` in root pixels. An explicit
        rectangle takes priority. Empty bounds select the monitor at the posting point or heading.
        Windows can use the optional TWAPI package `twapi_ui` to exclude the taskbar. Without it, Tk
        supplies primary screen bounds or the virtual desktop for points outside the primary screen.
        On X11, the optional `xrandr` utility supplies monitor rectangles cached for five seconds.
        Otherwise Tk supplies the virtual desktop. Use explicit bounds to exclude desktop panels.

        The first submenu opens after `-delay` milliseconds (default 120). Once a submenu is open,
        hovering over a sibling switches branches after at most 50 ms of scheduled delay. Motion
        within the row keeps the original deadline. Entering the current child cancels the switch.
        Use `-delay 0` for immediate hover opening on the next event loop turn.

        ## Observing popup actions
        Bind `<<TtkmenuActivity>>` on the Tk application root (`.`) for synchronous notifications.
        The event data (`%d`) is a Tcl list. The root menu pathname identifies the posting.
        The stable event destination allows a command to destroy its menu before completion.

        * `post menu X Y` reports a successful posting or heading switch at the requested screen coordinates.
        * `begin menu indices` identifies an enabled leaf by a list of original Tk indices from root to leaf.
          The models and lazy cascades are still available. Read them without invoking their postcommands.
        * `close menu reason` reports dismissal or a heading switch. On activation, `close menu invoke`
          falls between begin and finish.
        * `finish menu code` reports the Tcl completion code (zero on success), or `skipped` if the
          entry disappeared or changed before dispatch. It is sent while the application root exists.

        Listeners should only observe. They need not forward the command. Hover, highlighting and
        direct calls to the Tk model's `invoke` do not generate activation notifications.

        ## Events
        The original dropdown or context menu receives `<<MenuSelect>>` after its active index changes.
        Read it with `$menu index active`. Closing clears that index. On final dismissal the root receives
        `<<TtkmenuUnposted>>` after grab and focus restoration, before command invocation.
        A destroyed model cannot receive events.
        Use the close callback for guaranteed cleanup. The original menu stays unmapped, so bindings on
        its physical Map or Unmap events require adaptation.

        ## Navigation
        Up and Down wrap over enabled rows. Home and End select the first and last available rows.
        Right opens a submenu. Left and Escape return to the parent, and Escape at the root dismisses
        the menu. Return and Space invoke the active row. Underlined mnemonics and initial letters
        support keyboard selection. Use the wheel or Page Up and Page Down in tall menus.
    }
}

namespace eval ::ttkmenu::private {}

### Public commands

proc ::ttkmenu::popup {args} {
    # Displays a themed view of an existing Tk menu.
    #  menu - Tk menu pathname. The presenter never posts it natively.
    #  x - Horizontal root coordinate in pixels.
    #  y - Vertical root coordinate in pixels.
    #  -style - Style to look up. Defaults to TPopupMenu.
    #  -delay - Hover delay for cascading menus in milliseconds, default 120.
    #  -bounds - Optional work area as a list of left, top, width and height in pixels.
    #  -wait - Boolean or auto. Auto waits on Windows and returns immediately elsewhere.
    #  -labelcommand - Command prefix receiving the menu, entry index and original label.
    #  -onclose - Command prefix called once with the root menu path and the dismissal reason.
    # Returns: The root menu path, or the empty string for an empty menu.
    # Synopsis: menu x y ?-style name? ?-delay ms? ?-bounds rectangle? ?-wait mode? ?-onclose prefix? ?-labelcommand prefix?
    argparse -pfirst -help {Display a themed context menu} {
        {menu -help {Existing Tk menu}}
        {x -type integer -help {Root X coordinate}}
        {y -type integer -help {Root Y coordinate}}
        {-style= -default TPopupMenu -help {Menu style name}}
        {-delay= -type integer -default 120 -help {Cascade delay in milliseconds}}
        {-bounds= -default {} -help {Work area as left top width height}}
        {-wait= -default auto -help {Wait for dismissal: auto or boolean}}
        {-labelcommand= -default {} -help {Command prefix returning styled label fragments}}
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
    return [::ttkmenu::private::Post $menu $x $y $style $delay $bounds $wait $onclose {} $labelcommand]
}

proc ::ttkmenu::private::CheckBounds {bounds} {
    # Validate explicit work areas before changing any open session.
    if {![llength $bounds]} {
        return
    }
    if {[llength $bounds] != 4 || ![string is integer -strict [lindex $bounds 0]] ||\
                ![string is integer -strict [lindex $bounds 1]] || ![string is integer -strict [lindex $bounds 2]] ||\
                ![string is integer -strict [lindex $bounds 3]] || [lindex $bounds 2] < 8 || [lindex $bounds 3] < 8} {
        return -code error "-bounds requires integer left top width height with both dimensions at least 8"
    }
}

proc ::ttkmenu::private::WorkArea {menu x y bounds} {
    # Resolve the posting monitor once per root. Cascades stay on the same monitor.
    if {[llength $bounds]} {
        CheckBounds $bounds
        return $bounds
    }
    set desktop [list [winfo vrootx $menu] [winfo vrooty $menu] [winfo vrootwidth $menu] [winfo vrootheight $menu]]
    switch -- [tk windowingsystem] {
        win32 {
            # Tk's virtual root spans all monitors. TWAPI supplies the taskbar-free rectangle.
            variable TriedTwapi
            if {![info exists TriedTwapi]} {
                set TriedTwapi 1
                catch {package require twapi_ui}
            }
            if {[llength [info commands ::twapi::get_display_monitor_from_point]] && ![catch {
                set monitor [::twapi::get_display_monitor_from_point $x $y -default nearest]
                lassign [dict get [::twapi::get_display_monitor_info $monitor] -workarea] l t r b
                set area [list $l $t [expr {$r-$l}] [expr {$b-$t}]]
                CheckBounds $area
            }]} {
                return $area
            }
            set width [winfo screenwidth $menu]
            set height [winfo screenheight $menu]
            if {$x >= 0 && $x < $width && $y >= 0 && $y < $height} {
                return [list 0 0 $width $height]
            }
        }
        x11 {
            # Cache RandR results across heading changes. The utility is optional.
            variable Screens
            set display [winfo screen $menu]
            set now [clock milliseconds]
            if {![info exists Screens($display)] || $now >= [lindex $Screens($display) 0]} {
                set monitors {}
                if {![catch {exec xrandr --display $display --listactivemonitors} output]} {
                    foreach line [split $output \n] {
                        if {[regexp {([0-9]+)/[0-9]+x([0-9]+)/[0-9]+([+-][0-9]+)([+-][0-9]+)} $line -> w h l t]
                                && $w >= 8 && $h >= 8} {
                            lappend monitors [list [expr {int($l)}] [expr {int($t)}] $w $h]
                        }
                    }
                }
                set Screens($display) [list [expr {$now+5000}] $monitors]
            }
            foreach area [lindex $Screens($display) 1] {
                lassign $area l t w h
                if {$x >= $l && $x < $l+$w && $y >= $t && $y < $t+$h} {
                    return $area
                }
            }
        }
    }
    return $desktop
}

proc ::ttkmenu::private::Activity {phase menu args} {
    # The model and presenter can both disappear during the callback.
    if {[llength [info commands ::winfo]] && [winfo exists .]} {
        event generate . <<TtkmenuActivity>> -data [list $phase $menu {*}$args]
    }
}

proc ::ttkmenu::private::Post {menu x y style delay bounds wait onclose bar labelcommand} {
    # Share session ownership between context menus and dropdowns.
    variable ::ttkmenu::Session
    variable ::ttkmenu::Serial
    if {$bar eq {}} {
        set bounds [WorkArea $menu $x $y $bounds]
    }
    llength $onclose
    llength $labelcommand
    if {$Session ne {}} {
        $Session close replace
        if {$Session ne {}} {
            return [::ttkmenu::posted]
        }
    }
    while {[winfo exists .ttkmenu[incr Serial]]} {
        # Skip window names already owned by the application.
    }
    set session [::ttkmenu::private::Presenter new $menu .ttkmenu$Serial $style $delay $bounds $onclose $bar $labelcommand]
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
    set secondary [ttk::style lookup $style -secondaryforeground]
    if {$secondary eq {}} {
        set secondary #
        foreach front [winfo rgb $menu [dict get $palette foreground]] back [winfo rgb $menu [dict get $palette background]] {
            append secondary [format %02x [expr {(2*$front+$back)/(3*257)}]]
        }
    }
    dict set palette secondaryforeground $secondary
    return $palette
}

### Popup surface

proc ::ttkmenu::private::SvgIndicator {menu kind size color cacheVar} {
    # Share rasterized SVGs across rows and submenus during one popup session.
    upvar 1 $cacheVar cache
    set rgb [lmap component [winfo rgb $menu $color] {
        expr {round($component/257.0)}
    }]
    set ink [format "#%02x%02x%02x" {*}$rgb]
    set key [list $kind $size $ink]
    if {![dict exists $cache $key]} {
        switch -- $kind {
            check {
                set shape {<path d="M2 8.5 L6.25 12.5 L14 3.5" fill="none" stroke="%s" stroke-width="2.2"
                        stroke-linecap="round" stroke-linejoin="round"/>}
            }
            radio {
                set shape {<circle cx="8" cy="8" r="4.75" fill="%s"/>}
            }
            arrow {
                set shape {<path d="M5.75 3.5 L10.25 8 L5.75 12.5" fill="none" stroke="%s" stroke-width="2"
                        stroke-linecap="round" stroke-linejoin="round"/>}
            }
        }
        set svg [format {<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 16 16">
            %s
        </svg>} $size $size [format $shape $ink]]
        dict set cache $key [image create photo -format svg -data $svg]
    }
    return [dict get $cache $key]
}

proc ::ttkmenu::private::Indicators {menu style palette rows cacheVar} {
    # Resolve each used indicator once and reserve the largest dimensions across states.
    upvar 1 $cacheVar cache
    set mode [ttk::style lookup $style -indicatormode {} canvas]
    if {$mode ni {canvas svg}} {
        return -code error "-indicatormode must be canvas or svg"
    }
    set unit [dict get $palette unit]
    set size [ttk::style lookup $style -indicatorsize {} auto]
    if {$size eq {auto}} {
        if {$mode eq {svg}} {
            set size [expr {max(8,round(0.8*$unit))}]
        } else {
            set size $unit
        }
    } elseif {[catch {winfo pixels $menu $size} size] || $size < 1} {
        return -code error "-indicatorsize must be auto or a positive Tk distance"
    }
    set result [dict create size $size]
    foreach row $rows {
        set type [dict get $row type]
        switch -- $type {
            checkbutton - radiobutton {
                if {![dict get $row -indicatoron]} {
                    continue
                }
                set kind [expr {$type eq {checkbutton} ? {check} : {radio}}]
                set flags selected
            }
            cascade {
                set kind arrow
                set flags {}
            }
            default {
                continue
            }
        }
        if {[dict exists $result $type]} {
            continue
        }
        set width $unit
        set height $unit
        foreach {state field} {normal foreground active activeforeground disabled disabledforeground} {
            set states $flags
            if {$state ne {normal}} {
                lappend states $state
            }
            set icon [ttk::style lookup $style -${kind}image $states]
            if {$icon eq {} || [catch {image type $icon}]} {
                set icon {}
                if {$mode eq {svg}} {
                    set icon [SvgIndicator $menu $kind $size [dict get $palette $field] cache]
                }
            }
            if {$icon eq {}} {
                set width [expr {max($width,$size)}]
                set height [expr {max($height,$size)}]
            } else {
                set width [expr {max($width,[image width $icon])}]
                set height [expr {max($height,[image height $icon])}]
            }
            dict set result $type $state $icon
        }
        dict set result $type width $width
        dict set result $type height $height
    }
    return $result
}

proc ::ttkmenu::private::FragmentFont {face options cacheName} {
    # Cache anonymous font descriptions for this layout. Tk owns their lifetime.
    upvar 1 $cacheName cache
    if {![dict size $options]} {
        return $face
    }
    set key [list $face $options]
    if {![dict exists $cache $key]} {
        if {$face in [font names]} {
            set base [font configure $face]
        } else {
            set base [font actual $face]
        }
        dict set cache $key [dict merge $base $options]
    }
    return [dict get $cache $key]
}

proc ::ttkmenu::private::PrepareLabel {menu row palette prefix cacheName} {
    # Resolve presentation once per layout, keeping the model label and index for navigation.
    upvar 1 $cacheName cache
    set face [dict get $row -font]
    if {$face eq {}} {
        set face [dict get $palette font]
    }
    dict set row face $face
    set label [dict get $row -label]
    set index [dict get $row index]
    set fragments {}
    if {[llength $prefix]} {
        set fragments [uplevel #0 [list {*}$prefix $menu $index $label]]
    }
    set ascent [font metrics $face -ascent]
    set descent [font metrics $face -descent]
    if {![llength $fragments]} {
        set pixels [font measure $face $label]
        dict set row runs [list [list $label $face {} $pixels $ascent]]
        dict set row labelWidth $pixels
        dict set row labelHeight [expr {$ascent+$descent}]
        dict set row baseline [expr {$ascent-($ascent+$descent)/2}]
        return $row
    }
    set width 0
    set joined {}
    set runs {}
    foreach fragment $fragments {
        if {([llength $fragment] % 2) == 0} {
            return -code error {expected a label fragment with text followed by option/value pairs}
        }
        set text [lindex $fragment 0]
        append joined $text
        set options {}
        set color {}
        foreach {key value} [lrange $fragment 1 end] {
            switch -exact -- $key {
                -weight {
                    if {$value ni {normal bold}} {
                        return -code error {fragment -weight must be normal or bold}
                    }
                    dict set options $key $value
                }
                -slant {
                    if {$value ni {roman italic}} {
                        return -code error {fragment -slant must be roman or italic}
                    }
                    dict set options $key $value
                }
                -underline {
                    if {![string is boolean -strict $value]} {
                        return -code error {fragment -underline must be boolean}
                    }
                    dict set options $key $value
                }
                -foreground {
                    if {$value eq {default}} {
                        set color {}
                    } elseif {$value eq {secondary}} {
                        set color [dict get $palette secondaryforeground]
                    } else {
                        winfo rgb $menu $value
                        set color $value
                    }
                }
                default {
                    return -code error "unknown label fragment option \"$key\""
                }
            }
        }
        set font [FragmentFont $face $options cache]
        set pixels [font measure $font $text]
        set rise [font metrics $font -ascent]
        set fall [font metrics $font -descent]
        set ascent [expr {max($ascent,$rise)}]
        set descent [expr {max($descent,$fall)}]
        incr width $pixels
        lappend runs [list $text $font $color $pixels $rise]
    }
    if {$joined ne $label} {
        return -code error "label fragments must reproduce the label of $menu entry $index"
    }
    dict set row runs $runs
    dict set row labelWidth $width
    dict set row labelHeight [expr {$ascent+$descent}]
    dict set row baseline [expr {$ascent-($ascent+$descent)/2}]
    return $row
}

proc ::ttkmenu::private::FitLabel {row space} {
    # Reserve one ellipsis for the entire row, even if a complete fragment must be dropped.
    if {[dict get $row labelWidth] <= $space} {
        return $row
    }
    set face [dict get $row face]
    set dots [font measure $face …]
    incr space -$dots
    set visible {}
    set count 0
    foreach run [dict get $row runs] {
        lassign $run text font color pixels rise
        if {$pixels > $space} {
            set lo 0
            set hi [string length $text]
            while {$lo < $hi} {
                set mid [expr {($lo+$hi)/2}]
                if {[font measure $font [string range $text 0 $mid]] <= $space} {
                    set lo [expr {$mid+1}]
                } else {
                    set hi $mid
                }
            }
            if {$lo > 0} {
                set text [string range $text 0 $lo-1]
                lappend visible [list $text $font $color [font measure $font $text] $rise]
                incr count $lo
            }
            break
        }
        lappend visible $run
        incr count [string length $text]
        incr space -$pixels
    }
    if {$space >= 0} {
        lappend visible [list … $face {} $dots [font metrics $face -ascent]]
    }
    dict set row visibleChars $count
    dict set row runs $visible
    return $row
}

proc ::ttkmenu::private::PaintLabel {c x y row fg normal {tag {}}} {
    # Align mixed fonts on one baseline and translate the model mnemonic to a local index.
    set base [expr {$y+[dict get $row baseline]}]
    set u [dict get $row -underline]
    if {($u eq {}) || ([dict exists $row visibleChars] && ($u >= [dict get $row visibleChars]))} {
        set u -1
    }
    foreach run [dict get $row runs] {
        lassign $run text font color pixels rise
        if {(!$normal) || ($color eq {})} {
            set color $fg
        }
        $c create text $x [expr {$base-$rise}] -anchor nw -text $text -font $font -fill $color -tags $tag
        if {($u >= 0) && ($u < [string length $text])} {
            set start [expr {$x+[font measure $font [string range $text 0 $u-1]]}]
            set end [expr {$start+[font measure $font [string index $text $u]]}]
            $c create line $start [expr {$base+1}] $end [expr {$base+1}] -fill $color -tags $tag
        }
        incr u -[string length $text]
        incr x $pixels
    }
}

proc ::ttkmenu::private::Measure {menu rows palette bounds indicators prefix} {
    # Align indicators, icons, labels, accelerators and cascade chevrons across all rows.
    dict with palette {}
    set top 0
    set indicatorWidth $unit
    set iconWidth 0
    set labelWidth 0
    set keyWidth 0
    set arrowWidth 0
    set fonts {}
    set measured {}
    foreach row $rows {
        dict set row top $top
        if {[dict get $row type] eq {separator}} {
            incr top [expr {2*$ypadding+1}]
        } else {
            set row [PrepareLabel $menu $row $palette $prefix fonts]
            set face [dict get $row face]
            set height [expr {max($unit,[dict get $row labelHeight])}]
            set image [dict get $row -image]
            if {$image ne {}} {
                set iconWidth [expr {max($iconWidth,[image width $image]+$xpadding)}]
                set height [expr {max($height,[image height $image])}]
            } elseif {[dict get $row -bitmap] ne {}} {
                set iconWidth [expr {max($iconWidth,$unit+$xpadding)}]
            }
            set type [dict get $row type]
            if {[dict exists $indicators $type] && ($type eq {cascade} || [dict get $row -indicatoron])} {
                set height [expr {max($height,[dict get $indicators $type height])}]
                if {$type eq {cascade}} {
                    set arrowWidth [dict get $indicators $type width]
                } else {
                    set indicatorWidth [expr {max($indicatorWidth,[dict get $indicators $type width])}]
                }
            }
            set labelWidth [expr {max($labelWidth,[dict get $row labelWidth])}]
            set key [dict get $row -accelerator]
            if {$key ne {}} {
                set keyWidth [expr {max($keyWidth,[font measure $face $key]+2*$xpadding)}]
            }
            incr top [expr {$height+2*$ypadding}]
        }
        dict set row bottom $top
        lappend measured $row
    }
    set labelX [expr {$indicatorWidth+2*$xpadding+$iconWidth}]
    set width [expr {min([lindex $bounds 2]-2,$labelX+$labelWidth+$keyWidth+$arrowWidth+2*$xpadding)}]
    set height [expr {min([lindex $bounds 3]-2,$top)}]
    set keyX [expr {$width-$xpadding-$arrowWidth}]
    set labelSpace [expr {$keyX-$keyWidth-$labelX}]
    if {$labelWidth > $labelSpace} {
        set measured [lmap row $measured {
            if {[dict get $row type] ne {separator}} {
                set row [FitLabel $row $labelSpace]
            }
            set row
        }]
    }
    return [dict create rows $measured width $width height $height total $top labelX $labelX keyX $keyX\
                    indicators $indicators indicatorWidth $indicatorWidth arrowWidth $arrowWidth\
                    labelSpace $labelSpace palette $palette active -1]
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
    set state normal
    set fg $foreground
    set bg $background
    if {![dict get $row enabled]} {
        set state disabled
        set fg $disabledforeground
    } elseif {$active == $number} {
        set state active
        set fg $activeforeground
        set bg $activebackground
    }
    $c create rectangle 0 $top $width $bottom -outline {} -fill $bg -tags $tag
    if {$type eq {cascade} || ([dict get $row selected] && [dict get $row -indicatoron])} {
        if {$type eq {cascade}} {
            set x [expr {$width-$xpadding-$arrowWidth/2}]
        } else {
            set x [expr {$xpadding+$indicatorWidth/2}]
        }
        set icon [dict get $indicators $type $state]
        if {$icon ne {} && ![catch {image type $icon}]} {
            $c create image $x $y -image $icon -tags $tag
        } else {
            set size [dict get $indicators size]
            set r [expr {max(3,$size/4)}]
            set stroke [expr {max(1,round($size/10.0))}]
            switch -- $type {
                checkbutton {
                    $c create line [expr {$x-$r}] $y [expr {$x-$r/4}] [expr {$y+$r}] [expr {$x+$r}]\
                            [expr {$y-$r}] -fill $fg -width $stroke -joinstyle round -tags $tag
                }
                radiobutton {
                    $c create oval [expr {$x-$r}] [expr {$y-$r}] [expr {$x+$r}] [expr {$y+$r}]\
                            -fill $fg -outline {} -tags $tag
                }
                cascade {
                    $c create line [expr {$x-$r/2}] [expr {$y-$r}] [expr {$x+$r/2}] $y [expr {$x-$r/2}]\
                            [expr {$y+$r}] -width $stroke -fill $fg -joinstyle round -tags $tag
                }
            }
        }
    }
    if {[dict get $row -image] ne {}} {
        $c create image [expr {$labelX-$xpadding}] $y -anchor e -image [dict get $row -image] -tags $tag
    } elseif {[dict get $row -bitmap] ne {}} {
        $c create bitmap [expr {$labelX-$xpadding}] $y -anchor e -bitmap [dict get $row -bitmap] -foreground $fg\
                -tags $tag
    }
    set face [dict get $row face]
    ::ttkmenu::private::PaintLabel $c $labelX $y $row $fg [expr {$state eq {normal}}] $tag
    $c create text $keyX $y -anchor e -text [dict get $row -accelerator] -font $face -fill $fg -tags $tag
}

oo::class create ::ttkmenu::private::Presenter {
    variable Root Window Style Delay Bounds OnClose Stack Tag Timer RefreshTimer Previous Focus GrabMode Closing
    variable Origin Armed SwitchTimer SwitchTarget Bar IndicatorCache LabelCommand

    constructor {menu window style delay bounds onclose bar labelcommand} {
        set LabelCommand $labelcommand
        set IndicatorCache {}
        set Bar $bar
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
        set SwitchTarget {}
    }

    destructor {
        my ClearIndicators
    }

    method ClearIndicators {} {
        # Only generated photos belong to the presenter.
        dict for {key photo} $IndicatorCache {
            catch {image delete $photo}
        }
        set IndicatorCache {}
    }

    method root {} {
        # Returns: The caller-owned root menu.
        return $Root
    }

    method owner {} {
        # Returns: The owning menubar object or an empty string for context menus.
        return $Bar
    }

    method change {menu x y bounds} {
        # Keep the root surface, grab and original focus while switching headings.
        after cancel $RefreshTimer
        set RefreshTimer {}
        my Trim 0 1
        if {$Closing} {
            return
        }
        set Bounds $bounds
        set old $Root
        set Root $menu
        ::ttkmenu::private::Activity close $old switch
        if {[winfo exists $old]} {
            event generate $old <<TtkmenuUnposted>> -data switch
        }
        if {$Closing} {
            return
        }
        set Origin [list $x $y]
        set Armed 0
        try {
            if {[my Open $Root $x $y] && !$Closing} {
                ::ttkmenu::private::Activity post $Root $x $y
            } elseif {!$Closing} {
                my close empty
            }
        } on error {message options} {
            if {!$Closing} {
                my close error
            }
            return -options $options $message
        }
    }

    method first {} {
        # Select the first enabled entry for keyboard posting.
        my Move Home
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
        ::ttkmenu::private::Activity post $Root $x $y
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
        } elseif {$reason ne {focus} && $Bar ne {} && [info object isa object $Bar] &&\
                    [winfo exists $Window] && [focus -displayof $Window] eq "$Window.c"} {
            # Tk can retain focus on a child of a hidden pane. Give the bar's toplevel
            # focus before destroying the popup so subsequent normal focus requests work.
            set owner [$Bar toplevel]
            if {[winfo exists $owner] && [winfo viewable $owner]} {
                focus $owner
            }
        }
        if {$Bar ne {} && [info object isa object $Bar]} {
            $Bar dismissed $reason
        }
        my Trim 0
        if {[winfo exists $Window]} {
            destroy $Window
        }
        try {
            ::ttkmenu::private::Activity close $Root $reason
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
            my ClearIndicators
            if {$Bar ne {}} {
                set Origin [$Bar anchor $Root]
                if {$Origin eq {}} {
                    my close cancel
                    return
                }
            }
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
        set palette [::ttkmenu::private::Palette $Style $menu]
        set indicators [::ttkmenu::private::Indicators $menu $Style $palette $rows IndicatorCache]
        set view [::ttkmenu::private::Measure $menu $rows $palette $Bounds $indicators $LabelCommand]
        if {($Closing) || (![winfo exists $menu])} {
            return 0
        }
        dict set view window $window
        dict set view menu $menu
        set width [dict get $view width]
        set height [dict get $view height]
        lassign $Bounds left top bw bh
        set right [expr {$left+$bw}]
        set bottom [expr {$top+$bh}]
        set direction right
        if {$depth} {
            # Continue in the parent's direction until the opposite side offers more room.
            set parent [lindex $Stack end]
            set direction [dict get $parent direction]
            set parentX [winfo rootx [dict get $parent window]]
            set roomLeft [expr {$parentX-$left}]
            set roomRight [expr {$right-$x}]
            if {$direction eq {right} && $width+2 > $roomRight && $roomLeft > $roomRight} {
                set direction left
            } elseif {$direction eq {left} && $width+2 > $roomLeft && $roomRight > $roomLeft} {
                set direction right
            }
            if {$direction eq {left}} {
                set x [expr {$parentX-$width-2}]
            }
        } elseif {$Bar ne {}} {
            # A tall dropdown must scroll on the larger side without covering its heading.
            set above [expr {[$Bar top]-$top}]
            set below [expr {$bottom-$y}]
            set upward [expr {$height+2 > $below && $above > $below}]
            set room [expr {$upward ? $above : $below}]
            if {$room >= 8} {
                set height [expr {min($height,$room-2)}]
                dict set view height $height
            }
            if {$upward} {
                set y [expr {[$Bar top]-$height-2}]
            }
        } else {
            # Prefer the opposite side of the pointer to sliding the menu under it.
            if {$x+$width+2 > $right && $x-$width-2 >= $left} {
                incr x [expr {-$width-2}]
            }
            if {$y+$height+2 > $bottom && $y-$height-2 >= $top} {
                incr y [expr {-$height-2}]
            }
        }
        dict set view direction $direction
        set x [expr {max($left,min($x,$left+$bw-$width-2))}]
        set y [expr {max($top,min($y,$top+$bh-$height-2))}]
        if {![winfo exists $window]} {
            toplevel $window -class Ttkmenu -borderwidth 0 -highlightthickness 0
            wm withdraw $window
            wm overrideredirect $window 1
            catch {wm attributes $window -type popup_menu}
            if {$Bar ne {}} {
                set owner [$Bar toplevel]
            } else {
                set owner [winfo toplevel [winfo parent $Root]]
            }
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

    method Trim {count {keepRoot 0}} {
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
            if {!$keepRoot || [llength $Stack]} {
                destroy [dict get $view window]
            }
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
            if {$Bar ne {} && [$Bar cget -keyboard]} {
                bind $window <Alt-KeyPress> "[namespace code {my HeadingKey %K %A}]; break"
            }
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

    method reposition {} {
        # Geometry management may finish after the first theme refresh.
        if {[$Bar anchor $Root] ne $Origin} {
            my ScheduleRefresh $Window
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
        set root $Root
        set indices {}
        foreach parent [lrange $Stack 0 $depth-1] {
            lappend indices [dict get [lindex [dict get $parent rows] [dict get $parent active]] index]
        }
        lappend indices $index
        ::ttkmenu::private::Activity begin $root $indices
        set code skipped
        try {
            my close invoke
            if {[winfo exists $menu] && [$menu index end] ne {none} && [$menu index end] >= $index &&\
                        [$menu type $index] eq [dict get $row type] && [$menu entrycget $index -state] ne {disabled} &&\
                        [$menu entrycget $index -label] eq [dict get $row -label]} {
                set code [catch {$menu invoke $index} result options]
                return -options $options $result
            }
        } finally {
            ::ttkmenu::private::Activity finish $root $code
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
        lassign [my Hit $x $y] depth number
        if {$SwitchTimer ne {}} {
            if {$action eq {motion} && $SwitchTarget eq [list $depth $number]} {
                return
            }
            after cancel $SwitchTimer
            set SwitchTimer {}
        }
        if {$depth < 0} {
            if {$Bar ne {} && [$Bar pointer $action $x $y]} {
                return
            }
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
            # Allow a short diagonal crossing into the existing child. Moving within the
            # same row keeps the original deadline. Do not pay the opening delay twice.
            after cancel $Timer
            set Timer {}
            set SwitchTarget [list $depth $number]
            set SwitchTimer [after [expr {min(50,$Delay)}] [namespace code [list my Switch $depth $number]]]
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

    method Switch {depth number} {
        # Replace the open branch directly once the pointer settles on a sibling.
        set SwitchTimer {}
        my Select $depth $number
        if {!$Closing && $number >= 0} {
            my Cascade $depth $number 0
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

    method HeadingKey {key char} {
        # The popup has focus, so the owning toplevel cannot see its Alt shortcuts.
        if {![$Bar shortcut $key] && !$Closing} {
            my Key $key $char
        }
    }

    method Key {key char} {
        # Route navigation and mnemonic input to the deepest open model.
        after cancel $Timer
        after cancel $SwitchTimer
        set SwitchTimer {}
        set Timer {}
        if {![llength $Stack]} {
            return
        }
        set depth [expr {[llength $Stack]-1}]
        set view [lindex $Stack end]
        set idx [dict get $view active]
        if {$Bar ne {} && !$depth} {
            if {$key eq {Escape}} {
                set bar $Bar
                set index [$bar index active]
                my close cancel
                if {[info object isa object $bar] && $::ttkmenu::Session eq {}} {
                    $bar navigate $index
                }
                return
            }
            if {$key eq {Left} || ($key eq {Right} && ($idx < 0 ||
                    [dict get [lindex [dict get $view rows] $idx] type] ne {cascade}))} {
                $Bar step $key 1
                return
            }
        }
        switch -- $key {
            F10 {
                if {$Bar ne {}} {
                    my close cancel
                }
            }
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


### Menubar creation and toplevel shortcuts
proc ::ttkmenu::menubar {path args} {
    # Creates a horizontal menubar backed by an existing Tk menu.
    #  path - Widget pathname to create.
    #  -menu - Required Tk menu containing the headings.
    #  -style - Heading style, default TMenubar.
    #  -popupstyle - Dropdown style, default TPopupMenu.
    #  -bounds - Optional work area as left, top, width and height in pixels.
    #  -keyboard - Handle F10 and Alt mnemonics in this toplevel, default true.
    #  -openonhover - Allow pointer motion to open the first dropdown, default false.
    #  -labelcommand - Label fragment command prefix for headings and dropdown entries.
    #  -hoverdelay - Initial heading hover delay in milliseconds, default 250.
    #  -delay - Nested cascade hover delay in milliseconds, default 120.
    # Returns: The new widget pathname.
    # Synopsis: path -menu menu ?-style name? ?-popupstyle name? ?-keyboard boolean? ?-openonhover boolean? ?-hoverdelay ms? ?-labelcommand prefix? ?-delay ms? ?-bounds rectangle?
    if {[winfo exists $path] || [namespace which -command ::$path] ne {}} {
        return -code error "window or command \"$path\" already exists"
    }
    ::ttkmenu::private::Menubar new $path {*}$args
    return $path
}

namespace eval ::ttkmenu::private {
    variable Bars {}
}

proc ::ttkmenu::private::Register {top bar add} {
    # Share one shortcut dispatcher among the bars in each toplevel.
    variable Bars
    if {$add} {
        dict lappend Bars $top $bar
        if {[llength [dict get $Bars $top]] > 1} {
            return
        }
    } else {
        if {![dict exists $Bars $top]} {
            return
        }
        set remaining [lsearch -all -inline -not -exact [dict get $Bars $top] $bar]
        if {[llength $remaining]} {
            dict set Bars $top $remaining
            return
        }
        dict unset Bars $top
        if {![winfo exists $top]} {
            return
        }
    }
    foreach pattern {<F10> <Alt-KeyPress>} {
        set script {if {[::ttkmenu::private::Shortcut %W %K]} {break}}
        if {$add} {
            bind $top $pattern +$script
        } else {
            set lines [split [bind $top $pattern] \n]
            bind $top $pattern [join [lsearch -all -inline -not -exact $lines $script] \n]
        }
    }
}

proc ::ttkmenu::private::Shortcut {widget key} {
    # Prefer the bar nearest to the focused widget, then creation order.
    variable Bars
    set top [winfo toplevel $widget]
    if {![dict exists $Bars $top]} {
        return 0
    }
    set candidates {}
    foreach bar [dict get $Bars $top] {
        set rank [$bar rank $widget]
        if {$rank >= 0} {
            lappend candidates [list $rank $bar]
        }
    }
    foreach item [lsort -integer -index 0 $candidates] {
        if {[[lindex $item 1] shortcut $key]} {
            return 1
        }
    }
    return 0
}

oo::class create ::ttkmenu::private::Menubar {
    variable W Top Canvas Options Rows Palette Active Selected Previous Tag Height HoverTimer EmptyHeading

    constructor {path args} {
        # Keep the Tk window and expose only the documented widget commands.
        set W $path
        set EmptyHeading {}
        set HoverTimer {}
        set Active {}
        set Selected {}
        set Previous {}
        set Rows {}
        set Tag TtkmenuBar[namespace tail [self]]
        set Options [dict create -menu {} -style TMenubar -popupstyle TPopupMenu -keyboard 1\
                -labelcommand {} -openonhover 0 -hoverdelay 250 -delay 120 -bounds {}]
        canvas $W -borderwidth 0 -highlightthickness 0 -takefocus 0 -width 1 -height 1
        # Receive theme changes even before the geometry manager first maps the bar.
        winfo id $W
        set Top [winfo toplevel $W]
        set Canvas [namespace current]::surface
        rename ::$W $Canvas
        interp alias {} ::$W {} [self] dispatch
        my Configure {*}$args
        bind $W <Destroy> [namespace code {my destroy}]
        bind $W <Configure> [namespace code {my Resize %w}]
        bind $W <Unmap> [namespace code {my unpost}]
        bind $W <Motion> [namespace code {my pointer motion %X %Y}]
        bind $W <Leave> [namespace code {my Leave}]
        bind $W <ButtonPress-1> [namespace code {my pointer press %X %Y}]
        bind $W <ButtonRelease-1> [namespace code {my pointer release %X %Y}]
        bind $W <KeyPress> [namespace code {my Key %K}]
        bind $W <FocusOut> [namespace code {my Leave}]
        # The public refresh unposts the dropdown. Tk may still have it in the theme event queue.
        bind $W <<ThemeChanged>> [namespace code {my Measure}]
        bind $Tag <Destroy> [namespace code {my Detached}]
        ::ttkmenu::private::Register $Top [self] 1
    }

    destructor {
        # Detach from the model and remove only this widget's shortcut registration.
        if {![info exists Canvas]} {
            return
        }
        my CancelHover
        ::ttkmenu::private::Register $Top [self] 0
        bind $Tag <Destroy> {}
        my Detach
        if {[my Owns]} {
            ::ttkmenu::unpost
        }
        if {[winfo exists $W]} {
            bind $W <Destroy> {}
            destroy $W
        }
        interp alias {} ::$W {}
    }

    method dispatch {command args} {
        # Forward widget commands without exposing the controller object.
        switch -- $command {
            cget - configure - refresh - post - unpost - activate - index - identify - bbox {
                return [my $command {*}$args]
            }
            default {
                return -code error "unknown menubar command \"$command\""
            }
        }
    }

    ### Widget methods
    method cget {option} {
        # Returns: The current value of a widget option.
        return [dict get $Options $option]
    }

    method configure {args} {
        # Query the option dictionary or change one or more option values.
        if {![llength $args]} {
            return $Options
        }
        if {[llength $args] == 1} {
            return [my cget [lindex $args 0]]
        }
        my Configure {*}$args
    }

    method refresh {} {
        # Rebuild heading geometry after changes to the menu or theme.
        my unpost
        my Measure
    }

    method index {index} {
        # Return an original menu index, skipping hidden tearoff handles.
        switch -- $index {
            active {
                return $Active
            }
            none {
                return {}
            }
        }
        set menu [my cget -menu]
        if {$menu eq {}} {
            return {}
        }
        set i [$menu index $index]
        if {[dict exists $Rows $i]} {
            return $i
        }
        return {}
    }

    method bbox {index} {
        # Returns: Heading bounds as local x, y, width and height.
        set i [my index $index]
        if {$i eq {}} {
            return {}
        }
        set row [dict get $Rows $i]
        return [list [dict get $row x] 0 [dict get $row width] $Height]
    }

    method identify {x y} {
        # Returns: Heading at local coordinates, including disabled headings.
        if {$y >= 0 && $y < $Height && $x >= 0 && $x < [winfo width $W]} {
            dict for {i row} $Rows {
                if {$x < [dict get $row x]+[dict get $row width]} {
                    return $i
                }
            }
        }
        return {}
    }

    method activate {index} {
        # Highlight an enabled heading without posting its menu.
        set i [my index $index]
        if {![my Enabled $i]} {
            set i {}
        }
        if {$Active ne $i} {
            my CancelHover
            set Active $i
            my Draw
        }
    }

    method post {index} {
        # Open a cascade or invoke a top-level command.
        my Open [my index $index] 0
    }

    method unpost {} {
        # Dismiss only this bar's dropdown and leave keyboard navigation.
        my CancelHover
        if {[my Owns]} {
            ::ttkmenu::unpost
        }
        my Restore
        my dismissed
    }

    ### Model and style management

    method Configure {args} {
        # Validate all options before detaching the previous model.
        if {[llength $args] % 2} {
            return -code error {expected option/value pairs}
        }
        set next $Options
        foreach {key value} $args {
            if {![dict exists $Options $key]} {
                return -code error "unknown option \"$key\""
            }
            dict set next $key $value
        }
        set menu [dict get $next -menu]
        if {![winfo exists $menu] || [winfo class $menu] ne {Menu}} {
            return -code error {expected -menu to name an existing Tk menu}
        }
        foreach key {-keyboard -openonhover} {
            if {![string is boolean -strict [dict get $next $key]]} {
                return -code error "$key must be boolean"
            }
        }
        llength [dict get $next -labelcommand]
        ::ttkmenu::private::CheckBounds [dict get $next -bounds]
        foreach key {-delay -hoverdelay} {
            set delay [dict get $next $key]
            if {![string is integer -strict $delay] || $delay < 0} {
                return -code error "$key must be a nonnegative integer"
            }
        }
        my unpost
        winfo id $menu
        my Measure $next
        my Detach
        set Options $next
        bindtags $menu [linsert [bindtags $menu] 0 $Tag]
    }

    method Detach {} {
        # Remove the destruction observer without altering application bindings.
        set menu [my cget -menu]
        if {$menu ne {} && [winfo exists $menu]} {
            bindtags $menu [lsearch -all -inline -not -exact [bindtags $menu] $Tag]
        }
    }

    method Detached {} {
        # Keep the widget available for attaching a replacement model.
        dict set Options -menu {}
        set Rows {}
        my unpost
        $Canvas delete all
    }

    method Measure {{settings {}}} {
        # Align headings with a common height while preserving the model indices.
        my CancelHover
        if {$settings eq {}} {
            set settings $Options
        }
        set menu [dict get $settings -menu]
        if {$menu eq {}} {
            return
        }
        set style [dict get $settings -style]
        set palette [::ttkmenu::private::Palette $style $menu]
        foreach key {background foreground} {
            dict set palette selected$key [ttk::style lookup $style -selected$key {} [dict get $palette active$key]]
        }
        dict with palette {}
        set rows {}
        set x 0
        set fonts {}
        set height $unit
        foreach row [::ttkmenu::private::ReadRows $menu] {
            set width [expr {2*$xpadding+1}]
            if {[dict get $row type] ne {separator}} {
                set row [::ttkmenu::private::PrepareLabel $menu $row $palette [dict get $settings -labelcommand] fonts]
                incr width [dict get $row labelWidth]
                set height [expr {max($height,[dict get $row labelHeight])}]
                set icon [dict get $row -image]
                if {$icon ne {}} {
                    incr width [expr {[image width $icon]+$xpadding}]
                    set height [expr {max($height,[image height $icon])}]
                }
            }
            dict set row x $x
            dict set row width $width
            dict set rows [dict get $row index] $row
            incr x $width
        }
        incr height [expr {2*$ypadding+1}]
        $Canvas configure -width [expr {max(1,$x)}] -height $height -background $background
        # Commit the measured headings only after every fragment has been validated.
        set Rows $rows
        set Height $height
        set Palette $palette
        my Draw
    }

    method Draw {} {
        # Paint hover and posted states separately, including the mnemonic underline.
        if {![info exists Palette] || ![info exists Height] || ![winfo exists $W]} {
            return
        }
        dict with Palette {}
        $Canvas delete all
        set y [expr {$Height/2}]
        dict for {i row} $Rows {
            set x [dict get $row x]
            set end [expr {$x+[dict get $row width]}]
            if {[dict get $row type] eq {separator}} {
                incr x $xpadding
                $Canvas create line $x $ypadding $x [expr {$Height-$ypadding}] -fill $separatorcolor
                continue
            }
            set fg $foreground
            if {![dict get $row enabled]} {
                set fg $disabledforeground
            } elseif {$i eq $Selected || $i eq $Active} {
                set state [expr {$i eq $Selected ? {selected} : {active}}]
                set fg [dict get $Palette ${state}foreground]
                $Canvas create rectangle $x 0 $end $Height -fill [dict get $Palette ${state}background] -outline {}
            }
            incr x $xpadding
            set icon [dict get $row -image]
            if {$icon ne {}} {
                $Canvas create image $x $y -anchor w -image $icon
                incr x [expr {[image width $icon]+$xpadding}]
            }
            set normal [expr {([dict get $row enabled]) && ($i ne $Selected) && ($i ne $Active)}]
            ::ttkmenu::private::PaintLabel $Canvas $x $y $row $fg $normal
        }
        $Canvas create line 0 [expr {$Height-1}] [winfo width $W] [expr {$Height-1}] -fill $bordercolor -tags border
    }

    ### Interaction with the shared popup presenter

    method Owns {} {
        # Check ownership before changing a shared popup session.
        set session $::ttkmenu::Session
        return [expr {$session ne {} && [$session owner] eq [self]}]
    }

    method Resize {width} {
        # Extend the border and keep a posted dropdown attached to its heading.
        $Canvas coords border 0 [expr {$Height-1}] $width [expr {$Height-1}]
        if {[my Owns]} {
            $::ttkmenu::Session reposition
        }
    }

    method anchor {{menu {}}} {
        # Return the current dropdown origin after the theme resizes the headings.
        if {![my Enabled $Selected] || [dict get $Rows $Selected type] ne {cascade} ||\
                    ($menu ne {} && [dict get $Rows $Selected -menu] ne $menu)} {
            return {}
        }
        set x [expr {[winfo rootx $W]+[dict get $Rows $Selected x]}]
        return [list $x [expr {[my top]+[winfo height $W]}]]
    }

    method top {} {
        # Returns: Root coordinate for upward placement.
        return [winfo rooty $W]
    }

    method toplevel {} {
        # Returns: The bar's toplevel, independent of the model's parent.
        return $Top
    }

    method Enabled {i} {
        # Skip disabled headings and separators.
        return [expr {[dict exists $Rows $i] && [dict get $Rows $i enabled]}]
    }

    method dismissed {{reason {}}} {
        # Remember an empty heading only while crossing the bar, without retaining the grab.
        if {$reason ne {empty}} {
            set EmptyHeading {}
        }
        set Selected {}
        set Active {}
        my Draw
    }

    method Open {i keyboard {motion 0}} {
        # Switch menus in the current session or begin a new asynchronous session.
        my CancelHover
        if {![my Enabled $i]} {
            return
        }
        set menu [my cget -menu]
        if {[$menu index end] in {{} none} || [$menu index end] < $i ||\
                    [$menu type $i] ne [dict get $Rows $i type] || [$menu entrycget $i -state] eq {disabled} ||\
                    [$menu entrycget $i -label] ne [dict get $Rows $i -label]} {
            my refresh
            return
        }
        if {[$menu type $i] ne {cascade}} {
            my unpost
            $menu invoke $i
            return
        }
        set child [$menu entrycget $i -menu]
        if {![winfo exists $child]} {
            return
        }
        my Restore
        set EmptyHeading [expr {$motion ? $i : {}}]
        set Selected $i
        lassign [my anchor] x y
        set center [expr {$x+[dict get $Rows $i width]/2}]
        set bounds [::ttkmenu::private::WorkArea $menu $center [my top] [my cget -bounds]]
        set Active $i
        my Draw
        if {[my Owns]} {
            $::ttkmenu::Session change $child $x $y $bounds
        } else {
            ::ttkmenu::private::Post $child $x $y [my cget -popupstyle] [my cget -delay] $bounds 0 {} [self] [my cget -labelcommand]
        }
        if {$keyboard && [winfo exists $W] && [my Owns]} {
            $::ttkmenu::Session first
        }
    }

    method CancelHover {} {
        # A pending first dropdown belongs to the current heading only.
        if {$HoverTimer ne {}} {
            after cancel $HoverTimer
            set HoverTimer {}
        }
    }

    method OpenHovered {i} {
        # Another menu or a modal dialog may have taken the grab during the delay.
        set HoverTimer {}
        if {$Active ne $i || ![winfo viewable $W] || $::ttkmenu::Session ne {} || [grab current $W] ne {}} {
            return
        }
        if {[my Enabled $i] && [dict get $Rows $i type] eq {cascade}} {
            my Open $i 0 1
        }
    }

    method pointer {action x y} {
        # Use root coordinates for both ordinary and grab-redirected events.
        set x [expr {$x-[winfo rootx $W]}]
        set y [expr {$y-[winfo rooty $W]}]
        if {$x < 0 || $y < 0 || $x >= [winfo width $W] || $y >= [winfo height $W]} {
            return 0
        }
        set i [my identify $x $y]
        if {![my Enabled $i]} {
            if {![my Owns]} {
                my activate none
            }
            return 1
        }
        set cascade [expr {[dict get $Rows $i type] eq {cascade}}]
        if {$action eq {press} && $i eq $Selected} {
            my unpost
        } elseif {$cascade && ($action eq {press} || ($action eq {motion} && [my Owns] && $i ne $Selected))} {
            my Open $i 0 [expr {$action eq {motion}}]
        } elseif {!$cascade && $action eq {release}} {
            my Open $i 0
        } elseif {![my Owns]} {
            my activate $i
            if {$action eq {motion} && $cascade && $HoverTimer eq {} &&
                    $::ttkmenu::Session eq {} && [grab current $W] eq {}} {
                if {$EmptyHeading ne {}} {
                    if {$i ne $EmptyHeading} {
                        my Open $i 0 1
                    }
                } elseif {[my cget -openonhover]} {
                    set HoverTimer [after [my cget -hoverdelay] [namespace code [list my OpenHovered $i]]]
                }
            }
        }
        return 1
    }

    method Leave {} {
        # Retain the heading highlight during keyboard navigation or a dropdown.
        set EmptyHeading {}
        my CancelHover
        if {[focus] ne $W && ![my Owns]} {
            set Previous {}
            my activate none
        }
    }

    ### Keyboard navigation

    method rank {widget} {
        # Prefer the closest ancestor containing the input widget.
        if {![my cget -keyboard] || ![winfo viewable $W]} {
            return -1
        }
        set parent [winfo parent $W]
        set depth 0
        while {$widget ne {}} {
            if {$widget eq $parent} {
                return $depth
            }
            incr depth
            set widget [winfo parent $widget]
        }
        return [expr {$depth+1}]
    }

    method shortcut {key} {
        # Handle toplevel F10 and Alt shortcuts only for enabled headings.
        if {$key eq {F10} && ([focus] eq $W || [my Owns])} {
            my unpost
            return 1
        }
        dict for {i row} $Rows {
            if {![my Enabled $i]} {
                continue
            }
            if {$key eq {F10}} {
                my navigate $i
                return 1
            }
            set u [dict get $row -underline]
            if {$u ne {} && $u >= 0 && [string equal -nocase $key [string index [dict get $row -label] $u]]} {
                my Open $i 1
                return 1
            }
        }
        return 0
    }

    method navigate {i} {
        # Enter heading navigation while remembering the application focus.
        my CancelHover
        if {[focus] ne $W} {
            set Previous [focus]
            focus $W
        }
        my activate $i
    }

    method Restore {} {
        # Restore focus before the popup takes its own focus snapshot.
        if {[focus] eq $W && $Previous ne {} && [winfo exists $Previous]} {
            focus $Previous
        }
        set Previous {}
    }

    method step {key posting} {
        # Wrap at the ends. Top-level commands require explicit invocation.
        set keys [dict keys $Rows]
        set pos [lsearch -exact $keys $Active]
        set count [llength $keys]
        set delta [expr {$key eq {Left} ? -1 : 1}]
        foreach dummy $keys {
            set pos [expr {($pos+$delta)%$count}]
            set i [lindex $keys $pos]
            if {![my Enabled $i]} {
                continue
            }
            if {$posting && [dict get $Rows $i type] eq {cascade}} {
                my Open $i 1
            } else {
                if {$posting} {
                    my unpost
                }
                my navigate $i
            }
            return
        }
    }

    method Key {key} {
        # Route keys received while focus is on the heading strip.
        switch -- $key {
            Left - Right {
                my step $key 0
            }
            Down - Return - KP_Enter - space {
                my Open $Active 1
            }
            Escape {
                my unpost
            }
        }
    }
}

package provide ttkmenu 0.3
