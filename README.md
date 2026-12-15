# Themed context menus for Tk 9

ttkmenu 0.1 displays an existing Tk menu in a temporary canvas popup. The application keeps its menu commands, variables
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

## Dark theme example

Configure the style after selecting the application theme. Each theme keeps its own settings.

```tcl
ttk::style configure Plot.TPopupMenu -background #373737 -foreground #ededed\
        -disabledforeground #999999 -bordercolor #606060 -separatorcolor #535353\
        -activebackground #356893 -activeforeground white
bind . <Button-3> {::ttkmenu::popup .plotmenu %X %Y -style Plot.TPopupMenu}
```

## Integration

The model receives `<<MenuSelect>>` for hover previews. The popup releases its grab before invoking a command. For
cleanup, replace bindings on the original menu's `<Unmap>` with `<<TtkmenuUnposted>>` or supply an `-onclose` command
prefix. The prefix receives the root menu path and a reason such as `invoke`, `cancel`, `outside`, `focus`, `replace`,
`destroy`, `empty` or `error`. Cleanup runs before the selected command. Keep the menu alive until invocation completes.

Pass `-wait false` for asynchronous posting on all platforms. The default waits on Windows.  To constrain placement to a
particular monitor, supply its usable rectangle with `-bounds`.

## Scope

Version 0.1 supports single-column context menus, nested cascades, commands, separators, checkbuttons, radiobuttons,
images, keyboard navigation and vertical scrolling. Accelerators are displayed as hints.  Bind the corresponding
shortcuts in the application. Colors come from the popup style and images occupy a leading column. Tearoff handles are
skipped.

The presenter separates menu reading, measurement, drawing and interaction. A future menubar could reuse the same popup
tree and add heading navigation. This version does not implement a menubar, native menu accessibility or full
compatibility with every Tk menu option.

## Building and testing

Install Tcl and Tk 9, the argparse package and Tcllib. Run the following commands from the source directory
with a display available for the tests. Set TCLLIBPATH if dependencies are installed outside the Tcl package search
path.

```sh
prefix=/path/to/tcltk
./configure --prefix="$prefix" --with-tcl="$prefix/lib" --with-tk="$prefix/lib"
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
