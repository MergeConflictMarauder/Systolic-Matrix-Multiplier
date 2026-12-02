`timescale 1ns/1ps

// Exercise the memory agents independently of the APB control sequence.
module mem_agent_tb;
    import uvm_pkg::*;
    import matmul_pkg::*;
    import mem_pkg::*;
    `include "uvm_macros.svh"

    localparam int TEST_MEM_WORDS = 4;
    localparam int TRANSFER_BEATS = 2;
    localparam int IDLE_ADDRESS = 2;
    localparam logic [31:0] INITIAL_C_WORD = 32'hDEADBEEF;

    bit clk;
    bit reset = 1;
    mem_if a_mem_bus(clk, reset);
    mem_if b_mem_bus(clk, reset);
    mem_if c_mem_bus(clk, reset);

    always #5 clk = ~clk;

    class mem_agent_test extends uvm_test;
        `uvm_component_utils(mem_agent_test)

        mem_agent a_read_agent;
        mem_agent b_read_agent;
        mem_agent c_write_agent;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        local function mem_agent create_memory_agent(
            string instance_name,
            mem_mode_e mode,
            virtual mem_if bus
        );
            mem_agent agent;
            uvm_config_db#(mem_mode_e)::set(this, instance_name, "mode", mode);
            uvm_config_db#(virtual mem_if)::set(this, instance_name, "vif", bus);
            agent = mem_agent::type_id::create(instance_name, this);
            return agent;
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            a_read_agent = create_memory_agent("a_agent", MEM_READ, a_mem_bus);
            b_read_agent = create_memory_agent("b_agent", MEM_READ, b_mem_bus);
            c_write_agent = create_memory_agent("c_agent", MEM_WRITE, c_mem_bus);
        endfunction

        local function void mems_init();
            for (int bank = 0; bank < NUM_MEM_BANKS; bank++) begin
                for (int word = 0; word < TEST_MEM_WORDS; word++) begin
                    a_read_agent.driver.mem_model[bank][word] = 32'hA0 + bank * TEST_MEM_WORDS + word;
                    b_read_agent.driver.mem_model[bank][word] = 32'hB0 + bank * TEST_MEM_WORDS + word;
                    c_write_agent.driver.mem_model[bank][word] = INITIAL_C_WORD;
                end
            end
        endfunction

        local task check_transfers();
            // Hold enable high for two beats to verify that every request is serviced.
            for (int beat = 0; beat < TRANSFER_BEATS; beat++) begin
                a_mem_bus.enable = 2'b11;
                b_mem_bus.enable = 2'b10;  // Only bank 1 is enabled.
                c_mem_bus.enable = 2'b11;

                a_mem_bus.addr[0] = beat;
                a_mem_bus.addr[1] = beat + 1;
                b_mem_bus.addr = a_mem_bus.addr;
                c_mem_bus.addr = {NUM_MEM_BANKS{a_mem_bus.addr[0]}};
                c_mem_bus.write_data[0] = 32'hC0 + beat;
                c_mem_bus.write_data[1] = 32'hC4 + beat;

                @(negedge clk);
                if (a_mem_bus.read_data[0] !== 32'hA0 + beat ||
                    a_mem_bus.read_data[1] !== 32'hA5 + beat ||
                    b_mem_bus.read_data[0] !== 0 ||
                    b_mem_bus.read_data[1] !== 32'hB5 + beat ||
                    c_write_agent.driver.mem_model[0][beat] !== 32'hC0 + beat ||
                    c_write_agent.driver.mem_model[1][beat] !== 32'hC4 + beat)
                    `uvm_fatal("MEM_BEAT", $sformatf("Incorrect read or write on beat %0d", beat))
            end
        endtask

        local task check_disabled();
            a_mem_bus.enable = '0;
            b_mem_bus.enable = '0;
            c_mem_bus.enable = '0;
            for (int bank = 0; bank < NUM_MEM_BANKS; bank++)
                c_mem_bus.addr[bank] = IDLE_ADDRESS;

            @(negedge clk);
            if (a_mem_bus.read_data[0] !== 32'hA1 ||
                a_mem_bus.read_data[1] !== 32'hA6 ||
                c_write_agent.driver.mem_model[0][IDLE_ADDRESS] !== INITIAL_C_WORD ||
                c_write_agent.driver.mem_model[1][IDLE_ADDRESS] !== INITIAL_C_WORD)
                `uvm_fatal("MEM_IDLE", "Disabled banks changed")
        endtask

        local task check_reset();
            reset = 1;
            c_mem_bus.enable = '1;

            @(negedge clk);
            if (a_mem_bus.read_data !== '0 ||
                b_mem_bus.read_data !== '0 ||
                c_write_agent.driver.mem_model[0][IDLE_ADDRESS] !== INITIAL_C_WORD ||
                c_write_agent.driver.mem_model[1][IDLE_ADDRESS] !== INITIAL_C_WORD)
                `uvm_fatal("MEM_RESET", "Reset failed to clear read outputs or suppress writes")
        endtask

        task run_phase(uvm_phase phase);
            mem_reactive_seq a_sequence;
            mem_reactive_seq b_sequence;
            mem_reactive_seq c_sequence;

            phase.raise_objection(this);
            a_sequence = mem_reactive_seq::type_id::create("a_sequence", this);
            b_sequence = mem_reactive_seq::type_id::create("b_sequence", this);
            c_sequence = mem_reactive_seq::type_id::create("c_sequence", this);
            fork
                a_sequence.start(a_read_agent.sequencer);
                b_sequence.start(b_read_agent.sequencer);
                c_sequence.start(c_write_agent.sequencer);
            join_none

            mems_init();
            @(negedge clk);
            reset = 0;

            check_transfers();
            check_disabled();
            check_reset();

            `uvm_info("MEM_PASS", "Banked reads, writes, idle, and reset passed", UVM_LOW)
            phase.drop_objection(this);
        endtask
    endclass

    initial run_test("mem_agent_test");
endmodule
