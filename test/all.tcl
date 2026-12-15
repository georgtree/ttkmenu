package require tcltest
namespace import ::tcltest::*
package require Tcl 9.0-
package require textutil::adjust
package require ttkmenu
set currentDir [file normalize [file dirname [info script]]]
configure {*}$argv -testdir $currentDir
exit [runAllTests]
