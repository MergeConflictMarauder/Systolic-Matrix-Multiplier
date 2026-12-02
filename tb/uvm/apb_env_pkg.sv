// APB control environment for the matrix multiplier.
// The package contains the custom VIP driver, the test sequence, environment, and test.
package apb_env_pkg;
    import uvm_pkg::*;
    import apb_master_pkg::*;
    `include "uvm_macros.svh"

    // Adapts the generic APB master VIP to this testbench's clocking and read-response needs.
    class matmul_apb_driver extends apb_master_driver;
        `uvm_component_utils(matmul_apb_driver)

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        virtual task wait_for_reset();
            wait (vif.PRESET_N === 1'b1);
        endtask

        local task drive_transfer(apb_master_seq_item request);
            repeat (request.delay) @(posedge vif.PCLK);

            // APB setup phase: select the slave and present address, direction, and write data.
            // Falling-edge drives keep these signals stable around the DUT's rising edges.
            @(negedge vif.PCLK);
            vif.PADDR  <= request.addr;
            vif.PWRITE <= (request.apb_tr == apb_master_seq_item::WRITE);
            vif.PSEL   <= 1'b1;
            if (request.apb_tr == apb_master_seq_item::WRITE) begin
                vif.PWDATA <= request.data;
            end

            // APB access phase: assert PENABLE and wait for PREADY.
            @(negedge vif.PCLK);
            vif.PENABLE <= 1'b1;
            do @(posedge vif.PCLK); while (vif.PREADY !== 1'b1);

            // Return read data before finish_item() unblocks the waiting sequence.
            if (request.apb_tr == apb_master_seq_item::READ) begin
                request.data = vif.PRDATA;
            end

            @(negedge vif.PCLK);
            vif.PSEL    <= 1'b0;
            vif.PENABLE <= 1'b0;
        endtask

        virtual task get_and_drive();
            apb_master_seq_item request;
            forever begin
                seq_item_port.get_next_item(request);
                drive_transfer(request);
                seq_item_port.item_done();
            end
        endtask
    endclass

    `include "apb_seq.svh"

    // Configures one active APB master agent and installs the custom driver above.
    class matmul_apb_env extends uvm_env;
        `uvm_component_utils(matmul_apb_env)

        apb_master_agent master_agent;
        virtual apb_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            apb_master_config cfg;
            super.build_phase(phase);

            if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif))
                `uvm_fatal("APB_VIF", "Missing APB virtual interface")

            // The VIP requires a configuration object even though its defaults are used.
            cfg = apb_master_config::type_id::create("cfg");
            uvm_config_db#(apb_master_config)::set(this, "master_agent*", "apb_master_config", cfg);
            uvm_config_db#(virtual apb_if)::set(this, "master_agent.*", "apb_vif", vif);

            // Replace only this agent's driver; the third-party VIP remains unchanged.
            apb_master_driver::type_id::set_inst_override(matmul_apb_driver::get_type(),
                "master_agent.m_apb_master_driver", this);
            master_agent = apb_master_agent::type_id::create("master_agent", this);
        endfunction
    endclass

    // Runs the default configure/start/poll sequence after reset is released.
    class matmul_apb_test extends uvm_test;
        `uvm_component_utils(matmul_apb_test)

        matmul_apb_env env;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            env = matmul_apb_env::type_id::create("env", this);
        endfunction

        function void start_of_simulation_phase(uvm_phase phase);
            super.start_of_simulation_phase(phase);
            if ($test$plusargs("MATMUL_PRINT_TOPOLOGY"))
                uvm_top.print_topology();
            if ($test$plusargs("MATMUL_PRINT_ENV"))
                env.print();
        endfunction

        task run_phase(uvm_phase phase);
            matmul_apb_seq control_seq;

            // This objection covers both the reset wait and the complete APB sequence.
            phase.raise_objection(this);
            wait (env.vif.PRESET_N === 1'b1);

            control_seq = matmul_apb_seq::type_id::create("control_seq", this);
            if ($test$plusargs("MATMUL_PRINT_SEQ"))
                control_seq.print();
            `uvm_info("APB_SEQ_START", $sformatf("Starting %s on %s", control_seq.get_type_name(),
                      env.master_agent.m_sequencer.get_full_name()), UVM_HIGH)

            control_seq.start(env.master_agent.m_sequencer);
            phase.drop_objection(this);
        endtask
    endclass
endpackage
