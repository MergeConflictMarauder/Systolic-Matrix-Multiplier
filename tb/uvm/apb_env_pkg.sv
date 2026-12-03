// APB control environment for the matrix multiplier.
// The package contains the custom driver, the test sequence, environment, and test.
package apb_env_pkg;
    import uvm_pkg::*;
    import apb_master_pkg::*;
    `include "uvm_macros.svh"

    typedef apb_master_driver   master_drv;
    typedef apb_master_seq_item master_req;
    typedef apb_master_agent    master_agt;

    // Adapts the generic APB master for clocking and read-response needs.
    class apb_drv extends master_drv;
        `uvm_component_utils(apb_drv)

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        virtual task wait_for_reset();
            wait (vif.PRESET_N === 1'b1);
        endtask

        virtual task get_and_drive();
            master_req request;
            forever begin
                seq_item_port.get_next_item(request);
                repeat (request.delay) @(posedge vif.PCLK);

                // APB setup phase: select the slave and present address, direction, and write data.
                // Falling-edge drives keep these signals stable around the DUT's rising edges.
                @(negedge vif.PCLK);
                vif.PADDR  <= request.addr;
                vif.PWRITE <= (request.apb_tr == master_req::WRITE);
                vif.PSEL   <= 1'b1;
                if (request.apb_tr == master_req::WRITE) begin
                    vif.PWDATA <= request.data;
                end

                // APB access phase: assert PENABLE and wait for PREADY.
                @(negedge vif.PCLK);
                vif.PENABLE <= 1'b1;
                do @(posedge vif.PCLK); while (vif.PREADY !== 1'b1);

                // Return read data before finish_item() unblocks the waiting sequence.
                if (request.apb_tr == master_req::READ) begin
                    request.data = vif.PRDATA;
                end

                @(negedge vif.PCLK);
                vif.PSEL    <= 1'b0;
                vif.PENABLE <= 1'b0;
                seq_item_port.item_done();
            end
        endtask
    endclass

    `include "apb_seq.svh"

    // Configures one active APB master agent and installs the custom driver above.
    class apb_env extends uvm_env;
        `uvm_component_utils(apb_env)

        master_agt agent;
        virtual apb_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            apb_master_config cfg;
            super.build_phase(phase);

            if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif))
                `uvm_fatal("APB_VIF", "Missing APB virtual interface")

            // Set up the APB master agent configuration.
            cfg = apb_master_config::type_id::create("cfg");
            uvm_config_db#(apb_master_config)::set(this, "agent*", "apb_master_config", cfg);
            uvm_config_db#(virtual apb_if)::set(this, "agent.*", "apb_vif", vif);

            // Override the default driver with the custom one.
            master_drv::type_id::set_inst_override(apb_drv::get_type(),
                "agent.m_apb_master_driver", this);
            agent = master_agt::type_id::create("agent", this);
        endfunction
    endclass

    // Runs the default configure/start/poll sequence after reset is released.
    class apb_test extends uvm_test;
        `uvm_component_utils(apb_test)

        apb_env env;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            env = apb_env::type_id::create("env", this);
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
                      env.agent.m_sequencer.get_full_name()), UVM_HIGH)

            control_seq.start(env.agent.m_sequencer);
            phase.drop_objection(this);
        endtask
    endclass
endpackage
