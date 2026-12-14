# Modes are selected by Makefile; manual do run.do defaults to console mode.
if {![info exists MODE]} {set MODE sim}
if {$MODE eq "gui"} {
    # Stop the macro on failure or user Break; retain the GUI for debugging.
    onerror {abort}
    onbreak {abort}
} else {
    onerror {quit -code 1 -f}
    # Return to the macro and inspect test_passed after a simulator stop.
    # This handles both normal $finish and an incomplete/failed test.
    onbreak {resume}
}
if {[lsearch -exact {sim gui compile report} $MODE] < 0} {error "MODE must be sim, gui, compile or report"}
if {![info exists RUN]} {set RUN 0}
if {$RUN ne "0" && $RUN ne "1"} {error "RUN must be 0 or 1"}

# Questa macros must not locate themselves through [info script].
if {[info exists ::env(VITERBI_SIM)]} {
    set sim_dir [file normalize $::env(VITERBI_SIM)]
} else {set sim_dir [pwd]}
if {[info exists ::env(VITERBI_ROOT)]} {
    set root [file normalize $::env(VITERBI_ROOT)]
} else {set root [file normalize [file join $sim_dir ..]]}
if {[info exists ::env(VITERBI_TB)]} {
    set tb_dir [file normalize $::env(VITERBI_TB)]
} else {set tb_dir [file normalize [file join $root tb tb_ver1]]}
puts "MODE=$MODE SIM_DIR=$sim_dir"
puts "RTL_ROOT=$root"
puts "TESTBENCH_DIR=$tb_dir"
if {![file isdirectory $sim_dir]} {error "Simulation directory not found: $sim_dir"}
if {![file exists [file join $root src viterbi_top.v]]} {error "RTL not found in $root/src"}
if {![file exists [file join $tb_dir tb_viterbi_env.sv]]} {error "Testbench not found in $tb_dir"}
if {![info exists SUITE]} {
    if {$MODE eq "gui"} {set SUITE top} else {set SUITE all}
}
if {![info exists SEED]} {set SEED 12345}
if {![info exists COVERAGE]} {set COVERAGE 1}
if {![info exists STRICT_COVERAGE]} {set STRICT_COVERAGE 0}
if {![info exists FULL_DOUBLE]} {set FULL_DOUBLE 0}
if {![info exists EXHAUSTIVE]} {set EXHAUSTIVE 0}
if {![string is integer -strict $SEED]} {error "SEED must be an integer"}
foreach option {COVERAGE STRICT_COVERAGE FULL_DOUBLE EXHAUSTIVE} {
    if {[set $option] ne "0" && [set $option] ne "1"} {error "$option must be 0 or 1"}
}
if {$STRICT_COVERAGE && (!$COVERAGE || $SUITE ne "all")} {
    error "Strict coverage requires COVERAGE=1 and SUITE=all"
}
array set tops {bmu tb_viterbi_branch_metrics acs tb_viterbi_acs acsu tb_viterbi_acs_unit best tb_viterbi_best_state traceback tb_viterbi_traceback top tb_viterbi_env golden tb_viterbi_golden}
if {$SUITE eq "all"} {
    if {$MODE eq "gui"} {error "GUI uses one suite. Example: make gui SUITE=top"}
    set selected {bmu acs acsu best traceback top}
} else {
    if {![info exists tops($SUITE)]} {error "SUITE must be all, bmu, acs, acsu, best, traceback, top or golden"}
    set selected [list $SUITE]
}

cd $sim_dir
set build_dir [file join $sim_dir build]
file mkdir $build_dir
transcript file [file join $build_dir ${MODE}_${SUITE}_transcript.log]
source [file join $sim_dir coverage.do]
if {$MODE eq "report"} {
    viterbi_report_coverage $selected $build_dir $STRICT_COVERAGE
    quit -code 0 -f
}
if {![file exists modelsim.ini]} {vmap -c}
if {[file exists [file join $build_dir work]]} {vdel -lib [file join $build_dir work] -all}
vlib [file join $build_dir work]
vmap work [file join $build_dir work]

set source_list [open [file join $root src files.f] r]
set rtl {}
foreach line [split [read $source_list] "\n"] {
    set line [string trim $line]
    if {$line ne ""} {lappend rtl [file join $root $line]}
}
close $source_list
set compile_args [list -sv]
if {$COVERAGE} {lappend compile_args +cover=bcesft}
eval vlog $compile_args $rtl
vlog -sv "+incdir+$tb_dir" \
    "$tb_dir/viterbi_if.sv" "$tb_dir/viterbi_env_pkg.sv" \
    "$tb_dir/tb_viterbi_branch_metrics.sv" "$tb_dir/tb_viterbi_acs.sv" \
    "$tb_dir/tb_viterbi_acs_unit.sv" "$tb_dir/tb_viterbi_best_state.sv" \
    "$tb_dir/tb_viterbi_traceback.sv" "$tb_dir/tb_viterbi_env.sv"
# Existing suites still work before the optional new golden test is installed.
if {[file exists "$tb_dir/tb_viterbi_golden.sv"]} {
    vlog -sv "$tb_dir/tb_viterbi_golden.sv"
} elseif {$SUITE eq "golden"} {
    error "Install tb_viterbi_golden.sv in $tb_dir first"
}
if {$MODE eq "compile"} {
    puts "COMPILE PASS: no tests have been simulated."
    quit -code 0 -f
}

proc viterbi_check_completion {top} {
    set path sim:/$top/test_passed
    set raw [string trim [examine -radix binary $path]]
    puts "CHECK: $path = <$raw>"
    # examine can include the Verilog width/base prefix, depending on radix flags.
    set flag [string tolower $raw]
    if {$flag ne "1" && $flag ne "1'b1" && $flag ne "1'h1" && $flag ne "1'd1"} {
        error "FAIL: $top completion flag is <$raw>; expected a known one-bit 1"
    }
    puts "PASS: $top completed its checks"
}
proc viterbi_add_wave {path} {
    if {[catch {add wave -radix hexadecimal $path} message]} {
        puts "Wave not added: $path ($message)"
    }
}
proc viterbi_setup_waves {suite top} {
    view wave
    set base sim:/$top
    if {$suite eq "top" || $suite eq "golden"} {
        add wave -divider {Interface}
        foreach name {clk rstn viterbi_enable input_data output_done output_data} {
            viterbi_add_wave $base/dut/$name
        }
        add wave -divider {Decode}
        foreach name {control_state received_symbol symbol_index encoded_shift path_metrics next_metrics survivor_we survivor_addr tb_start tb_done} {
            viterbi_add_wave $base/dut/control/$name
        }
        add wave -divider {Traceback}
        foreach name {survivor_select survivor_memory tb_start tb_busy tb_done traceback_index traceback_state predecessor_older_bit decoded_work decoded_next best_state} {
            viterbi_add_wave $base/dut/traceback/$name
        }
    } else {
        add wave -divider {Unit inputs and outputs}
        viterbi_add_wave $base/dut/*
    }
    add wave -divider {Test status}
    viterbi_add_wave $base/test_passed
    if {$suite eq "golden"} {
        add wave -divider {Golden comparison}
        foreach name {vectors_checked received expected input_status output_status} {
            viterbi_add_wave $base/$name
        }
    }
    catch {configure wave -namecolwidth 280}
}

proc viterbi_load_suite {suite top seed build_dir root} {
    # Use a proper Tcl list so plusarg paths containing spaces remain one argument.
    set args [list -voptargs=+acc -wlf [file join $build_dir ${suite}.wlf] \
                   -sv_seed $seed work.$top +SEED=$seed]
    if {$suite eq "golden"} {
        if {[info exists ::GOLDEN_INPUT]} {
            set input_path [file normalize $::GOLDEN_INPUT]
        } else {set input_path [file normalize [file join $root tb golden_inout input.txt]]}
        if {[info exists ::GOLDEN_OUTPUT]} {
            set output_path [file normalize $::GOLDEN_OUTPUT]
        } else {set output_path [file normalize [file join $root tb golden_inout output.txt]]}
        if {![file exists $input_path] || ![file exists $output_path]} {
            error "Golden file not found: input=$input_path output=$output_path"
        }
        lappend args "+GOLDEN_INPUT=$input_path" "+GOLDEN_OUTPUT=$output_path"
    }
    if {$suite eq "top"} {
        lappend args "+FULL_DOUBLE=$::FULL_DOUBLE" "+EXHAUSTIVE=$::EXHAUSTIVE"
    }
    if {$::COVERAGE} {lappend args -coverage}
    eval vsim $args
}

if {$MODE eq "gui"} {
    set top $tops($SUITE)
    viterbi_load_suite $SUITE $top $SEED $build_dir $root
    onfinish stop
    log -r /*
    viterbi_setup_waves $SUITE $top
    run 0 ns
    if {$RUN eq "1"} {
        run -all
        viterbi_check_completion $top
        if {$COVERAGE} {coverage save [file join $build_dir ${SUITE}.ucdb]}
        catch {wave zoom full}
    } else {
        puts "GUI ready at time 0. Use Run buttons or type: run -all"
    }
    puts "GUI retained. Results: $build_dir"
    # No quit: keep the loaded simulation, waves and Transcript available.
} else {
    foreach suite $selected {
        set top $tops($suite)
        puts "RUN SUITE=$suite SEED=$SEED"
        viterbi_load_suite $suite $top $SEED $build_dir $root
        onfinish stop
        log -r /*
        run -all
        viterbi_check_completion $top
        if {$COVERAGE} {coverage save [file join $build_dir ${suite}.ucdb]}
        quit -sim
    }
    puts "FUNCTIONAL PASS: selected suites completed. Log: [file join $build_dir ${MODE}_${SUITE}_transcript.log]"
    if {$COVERAGE} {viterbi_report_coverage $selected $build_dir $STRICT_COVERAGE}
    quit -code 0 -f
}
