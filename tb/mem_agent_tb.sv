`timescale 1ns/1ps

// Exercise the memory agents independently of the APB control sequence.
module mem_agent_tb;
    import uvm_pkg::*;
    import mem_pkg::*;
    `include "uvm_macros.svh"

    bit clk;
    bit reset = 1;
    always #5 clk = ~clk;
    mem_if a_bus(clk, reset), b_bus(clk, reset), c_bus(clk, reset);

    class mem_agent_test extends uvm_test;
        `uvm_component_utils(mem_agent_test)
        mem_agent a, b, c;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            uvm_config_db#(mem_mode_e)::set(this, "a", "mode", READ);
            uvm_config_db#(mem_mode_e)::set(this, "b", "mode", READ);
            uvm_config_db#(mem_mode_e)::set(this, "c", "mode", WRITE);
            uvm_config_db#(virtual mem_if)::set(this, "a", "vif", a_bus);
            uvm_config_db#(virtual mem_if)::set(this, "b", "vif", b_bus);
            uvm_config_db#(virtual mem_if)::set(this, "c", "vif", c_bus);
            a = mem_agent::type_id::create("a", this);
            b = mem_agent::type_id::create("b", this);
            c = mem_agent::type_id::create("c", this);
        endfunction

        task run_phase(uvm_phase phase);
            mem_seq a_seq, b_seq, c_seq;
            phase.raise_objection(this);
            a_seq = new("a_seq");
            b_seq = new("b_seq");
            c_seq = new("c_seq");
            fork
                a_seq.start(a.sequencer);
                b_seq.start(b.sequencer);
                c_seq.start(c.sequencer);
            join_none

            for (int bank = 0; bank < 2; bank++) begin
                for (int addr = 0; addr < 4; addr++) begin
                    a.driver.mem_model[bank][addr] = 'hA0 + bank*4 + addr;
                    b.driver.mem_model[bank][addr] = 'hB0 + bank*4 + addr;
                    c.driver.mem_model[bank][addr] = 'hDEADBEEF;
                end
            end

            @(negedge clk);
            reset = 0;
            // Two successive accesses while enable stays asserted.
            for (int beat = 0; beat < 2; beat++) begin
                a_bus.enable = 2'b11;
                b_bus.enable = 2'b10;
                c_bus.enable = 2'b11;
                a_bus.addr[0] = beat;
                a_bus.addr[1] = beat + 1;
                b_bus.addr = a_bus.addr;
                c_bus.addr = {2{a_bus.addr[0]}};
                c_bus.write_data[0] = 32'hC0 + beat;
                c_bus.write_data[1] = 32'hC4 + beat;
                @(negedge clk);
                if (a_bus.read_data[0] !== 32'hA0 + beat || a_bus.read_data[1] !== 32'hA5 + beat ||
                    b_bus.read_data[0] !== 0 || b_bus.read_data[1] !== 32'hB5 + beat ||
                    c.driver.mem_model[0][beat] !== 32'hC0 + beat ||
                    c.driver.mem_model[1][beat] !== 32'hC4 + beat)
                    `uvm_fatal("MEM_BEAT", $sformatf("Incorrect read or write on beat %0d", beat))
            end

            a_bus.enable = 0;
            b_bus.enable = 0;
            c_bus.addr = {10'd2, 10'd2};
            c_bus.enable = 0;
            @(negedge clk);
            if (a_bus.read_data[0] !== 32'hA1 || a_bus.read_data[1] !== 32'hA6 ||
                c.driver.mem_model[0][2] !== 32'hDEADBEEF || c.driver.mem_model[1][2] !== 32'hDEADBEEF)
                `uvm_fatal("MEM_IDLE", "Disabled banks changed")

            reset = 1;
            c_bus.enable = 2'b11;
            @(negedge clk);
            if (a_bus.read_data !== '0 || b_bus.read_data !== '0 ||
                c.driver.mem_model[0][2] !== 32'hDEADBEEF || c.driver.mem_model[1][2] !== 32'hDEADBEEF)
                `uvm_fatal("MEM_RESET", "Reset failed to clear read outputs or suppress writes")
            `uvm_info("MEM_PASS", "Banked reads, writes, idle, and reset passed", UVM_LOW)
            phase.drop_objection(this);
        endtask
    endclass

    initial run_test("mem_agent_test");
endmodule
