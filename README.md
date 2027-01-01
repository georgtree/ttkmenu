# Themed context menus and menubars for Tk 9

ttkmenu 0.3 displays an existing Tk menu in a temporary canvas popup. The application keeps its menu commands, variables
and submenus. The popup draws its own border, disabled text, indicators and arrows using colors from the current ttk
theme. No compiled menu extension is required.

## Using an existing menu

Replace the call to `tk_popup` for the menus you want to theme. Pass root coordinates.

```tcl
package require ttkmenu
menu .plotmenu -tearoff 0
.plotmenu add command -label {Reset view} -command {puts reset}
.plotmenu add command -label {Compare pair} -state disabled
.plotmenu add separator
.plotmenu add checkbutton -label Grid -variable ::gridVisible
bind . <Button-3> {::ttkmenu::popup .plotmenu %X %Y}
```

Use the menu's `-postcommand` to enable actions based on the current selection. Each submenu runs its own postcommand
when opened. Changes to the model during display can be applied with `::ttkmenu::refresh`. This also closes any open
submenus.

## Emphasizing part of a label

Use `-labelcommand` to emphasize a name and give its identifier a secondary color. The callback
receives the menu, original entry index and literal label. Return an empty list for ordinary entries.

```tcl
menu .pick -tearoff 0
.pick add command -label {Waveform · V(out) (line1)} -command {puts line1}
proc styleEntry {menu index label} {
    if {($menu eq {.pick}) && ($index == 0)} {
        return [list [list {Waveform · }] [list V(out) -weight bold] [list { (line1)} -foreground secondary]]
    }
    return {}
}
bind . <Button-3> {::ttkmenu::popup .pick %X %Y -labelcommand styleEntry}
```

The fragments must reproduce the original label exactly. The same option works on
`ttkmenu::menubar` for headings and dropdowns. Run `wish examples/fragments.tcl` to try both
presentations with two identically named waveforms.

## Dark theme example

Configure the style after selecting the application theme. Each theme keeps its own settings.

```tcl
ttk::style configure Plot.TPopupMenu -background #373737 -foreground #ededed\
        -disabledforeground #999999 -bordercolor #606060 -separatorcolor #535353\
        -activebackground #356893 -activeforeground white -indicatormode svg
bind . <Button-3> {::ttkmenu::popup .plotmenu %X %Y -style Plot.TPopupMenu}
```

The default `canvas` mode draws indicators with canvas primitives. Use `svg` for antialiased
indicators that follow the row foreground. Override individual shapes with `-checkimage`,
`-radioimage` or `-arrowimage` and use `ttk::style map` for state-specific images.

## Adding a menubar

Create your usual Tk menu hierarchy. Pack the themed bar in the main window or an embedded frame.
The following example shares the context menu above with a Waveforms heading.

```tcl
menu .main -tearoff 0
.main add cascade -label Waveforms -underline 0 -menu .plotmenu
.main add command -label Help -command {puts Help}
ttkmenu::menubar .bar -menu .main -style TMenubar -popupstyle Plot.TPopupMenu
pack .bar -side top -fill x
```

Use F10 to navigate the headings or Alt+W to open Waveforms. Click a heading and move across the bar
to switch dropdowns. Set `-keyboard false` on an embedded bar to leave shortcuts to the main bar.
After changing headings, call `.bar refresh`. Dropdowns read their own entries each time they open.

To open the first dropdown on hover, enable it on the individual bar.

```tcl
.bar configure -openonhover 1 -hoverdelay 250
```

The default is click-to-open. Leaving the heading cancels the timer. Clicking opens the dropdown
immediately. Switching between open headings stays immediate in both modes.

## Integration

The model receives `<<MenuSelect>>` for hover previews. The popup releases its grab before invoking a command. For
cleanup, replace bindings on the original menu's `<Unmap>` with `<<TtkmenuUnposted>>` or supply an `-onclose` command
prefix. The prefix receives the root menu path and a reason such as `invoke`, `cancel`, `outside`, `focus`, `replace`,
`destroy`, `empty` or `error`. Cleanup runs before the selected command. Keep the menu alive until invocation completes.

To observe choices without replacing callbacks, bind `<<TtkmenuActivity>>` on the application root.
The event data is a Tcl list. A successful selection sends `post menu X Y`, `begin menu indices`,
`close menu invoke` and `finish menu 0` in order. An ordinary dismissal sends only post and close.
Read the live Tk indices at begin, before cleanup can destroy a submenu. A failed callback reports its
Tcl completion code. An action invalidated during dismissal reports `skipped`.

```tcl
bind . <<TtkmenuActivity>> {puts [list activity %d]}
```

Pass `-wait false` for asynchronous posting on all platforms. The default waits on Windows.  To constrain placement to a
particular monitor, supply its usable rectangle with `-bounds {left top width height}` on either
the popup or the menubar. Automatic detection uses TWAPI's optional `twapi_ui` on Windows and
`xrandr` on X11 when available. Both fall back to Tk screen information.

The default nested submenu delay is 120 ms. Switching between open branches uses a single delay capped
at 50 ms. Use `-delay 0` to remove the intentional delay for both actions.

## Scope

Version 0.3 supports single-column context menus, nested cascades, commands, separators, checkbuttons, radiobuttons,
images, keyboard navigation and vertical scrolling. Accelerators are displayed as hints.  Bind the corresponding
shortcuts in the application. Colors come from the popup style and images occupy a leading column. Tearoff handles are
skipped.

Menubars support a single horizontal row. Headings that exceed the available width are clipped.
Native menu accessibility, automatic overflow and full compatibility with every Tk menu option
are outside the scope of this release.

## Building and testing

Install Tcl and Tk 9, the argparse package and Tcllib. Run the following commands from the source directory
with a display available for the tests. Set TCLLIBPATH if dependencies are installed outside the Tcl package search
path.

```sh
prefix=/path/to/tcltk
./configure --prefix="$prefix" --exec-prefix="$prefix" --with-tcl="$prefix/lib" --with-tk="$prefix/lib"
make
make test
make shell SCRIPT=examples/waveforms.tcl
make install
```

In the example, Ctrl-click a curve to toggle its selection and right-click the plot to open the menu. Compare pair
requires exactly two curves. Switch the palette with the Dark palette entry.

Use `make dist-zip` to create a ZIP containing the installed directory tree. Extract it under the Tcl installation
prefix. Dependencies are installed separately. For a Visual Studio build, run `nmake /f makefile.vc INSTALLDIR=C:\Tcl
test` from the win directory with Tcl 9.1.

## Documentation

The source archive includes HTML and nroff manuals. Open `docs/index.html` for the overview and command reference. To
regenerate them, use `make doc` with the georgtree Ruff fork, Tcllib, Sphinx and sphinx-rtd-theme available. Generation
loads Tk and needs a display. The README supplies the overview. The namespace preamble and public command comments in
`ttkmenu.tcl` supply the reference.

## License

Distributed under the MIT license. See LICENSE.txt.
