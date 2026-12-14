# Raw coverage only. No exclusions, forced RTL values, or rounded-percent gate.
proc viterbi_vcover {args} {
    if {[info exists ::VCOVER]} {
        set executable $::VCOVER
    } else {
        set name vcover
        if {$::tcl_platform(platform) eq "windows"} {append name .exe}
        set executable [file join [file dirname [info nameofexecutable]] $name]
        if {![file exists $executable]} {set executable $name}
    }
    set command [linsert $args 0 $executable]
    # Capture stderr without treating a warning on stderr as a failed process.
    puts [eval exec $command [list 2>@1]]
}

proc viterbi_report_coverage {selected build_dir strict} {
    set databases {}
    foreach suite $selected {
        set path [file join $build_dir ${suite}.ucdb]
        if {![file exists $path]} {error "Coverage database missing: $path; run make sim first"}
        lappend databases $path
    }
    set tag [join $selected _]
    if {[llength $selected] > 1} {set tag regression}
    set merged [file join $build_dir ${tag}_merged.ucdb]
    eval viterbi_vcover [list merge $merged] $databases
    set summary [file join $build_dir ${tag}_coverage.txt]
    viterbi_vcover report -bydu -code bcesft -precision 2 -file $summary $merged
    viterbi_vcover report -bydu -code bcesft -details -below 100 \
        -file [file join $build_dir ${tag}_uncovered.txt] $merged
    viterbi_vcover report -bydu -code bcesft -xml \
        -file [file join $build_dir ${tag}_coverage.xml] $merged

    set handle [open $summary r]
    set data [read $handle]
    close $handle
    set handle [open [file join $build_dir ${tag}_coverage_gate.txt] w]
    puts $handle "Raw coverage gate: exact hits == active for EVERY applicable metric in EVERY RTL design unit."
    puts $handle "Zero active points are N/A. No coverage exclusions are applied."
    set units {}; set unit {}; set open_points 0; set total_active 0
    set parsed_metrics [dict create]; set format_ok 1
    foreach line [split $data "\n"] {
        if {[regexp {^Design Unit: (.+)$} $line -> unit]} {
            set unit [string trim $unit]
            lappend units $unit
            puts $handle "\n$unit"
        } elseif {[regexp {^\s+(Stmts|Branches|FEC Condition Terms|FEC Expression Terms|States|Transitions|Toggle Bins)\s+([0-9]+)\s+([0-9]+)\s+([0-9]+)\s+([0-9.]+)} $line -> metric active hits misses percent]} {
            dict lappend parsed_metrics $unit $metric
            if {$hits + $misses != $active} {error "Inconsistent coverage counts for $unit / $metric"}
            incr total_active $active
            if {$active == 0} {set status N/A} elseif {$hits == $active} {set status PASS} else {
                set status OPEN
                incr open_points [expr {$active - $hits}]
            }
            puts $handle "${metric}: $hits/$active ($status)"
        }
    }
    # Fail closed if a simulator version changes the report format. Otherwise
    # an unparsed condition/branch row could disappear from the 100% gate.
    foreach name $units {
        foreach metric {Stmts Branches {FEC Condition Terms} {FEC Expression Terms} States Transitions {Toggle Bins}} {
            if {![dict exists $parsed_metrics $name] ||
                [lsearch -exact [dict get $parsed_metrics $name] $metric] < 0} {
                set format_ok 0
                puts $handle "UNPARSED METRIC: $name / $metric"
            }
        }
    }
    set complete 1
    foreach name {viterbi_branch_metrics viterbi_acs viterbi_acs_unit viterbi_best_state viterbi_control viterbi_traceback viterbi_top} {
        if {[lsearch -exact $units work.$name] < 0} {
            set complete 0
            puts $handle "MISSING: work.$name"
        }
    }
    if {!$complete} {
        set status "NOT EVALUATED: partial design/suite"
    } elseif {!$format_ok} {
        set status "OPEN: unsupported/incomplete coverage report format"
    } elseif {$total_active == 0} {
        set status "OPEN: no active coverage points"
    } elseif {$open_points > 0} {
        set status "OPEN: $open_points uncovered points; see ${tag}_uncovered.txt and coverage_notes.md"
    } else {set status "PASS: every applicable metric in all seven RTL units is 100%"}
    puts $handle "\nVPLAN 7.1.1 $status"
    close $handle
    puts "VPLAN 7.1.1 $status"
    puts "Coverage report: $summary"
    if {$strict && (!$complete || !$format_ok || $total_active == 0 || $open_points > 0)} {
        error "100% coverage gate failed; functional PASS does not close VPLAN 7.1.1"
    }
}
