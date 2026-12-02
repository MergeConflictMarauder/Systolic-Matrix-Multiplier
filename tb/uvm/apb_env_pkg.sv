package apb_env_pkg;
    import uvm_pkg::*;
    import apb_master_pkg::*;
    `include "uvm_macros.svh"

    // Return read data in the request before finish_item() unblocks the sequence.
    class apb_driver extends apb_master_driver;
        `uvm_component_utils(apb_driver)

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        virtual task wait_for_reset();
            wait (vif.PRESET_N === 1'b1);
        endtask

        virtual task get_and_drive();
            apb_master_seq_item item;
            forever begin
                seq_item_port.get_next_item(item);
                repeat (item.delay) @(posedge vif.PCLK);

                // Drive on falling edges so setup and access are stable at the DUT.
                @(negedge vif.PCLK);
                vif.PADDR   <= item.addr;
                vif.PWRITE  <= (item.apb_tr == apb_master_seq_item::WRITE);
                vif.PSEL    <= 1'b1;
                if (item.apb_tr == apb_master_seq_item::WRITE)
                    vif.PWDATA <= item.data;

                @(negedge vif.PCLK);
                vif.PENABLE <= 1'b1;
                do @(posedge vif.PCLK); while (vif.PREADY !== 1'b1);
                if (item.apb_tr == apb_master_seq_item::READ)
                    item.data = vif.PRDATA;

                @(negedge vif.PCLK);
                vif.PSEL    <= 1'b0;
                vif.PENABLE <= 1'b0;
                seq_item_port.item_done();
            end
        endtask
    endclass

    `include "apb_seq.svh"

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

            cfg = apb_master_config::type_id::create("cfg");
            uvm_config_db#(apb_master_config)::set(this, "master_agent*", "apb_master_config", cfg);
            uvm_config_db#(virtual apb_if)::set(this, "master_agent.*", "apb_vif", vif);
            apb_master_driver::type_id::set_inst_override(apb_driver::get_type(),
                "master_agent.m_apb_master_driver", this);
            master_agent = apb_master_agent::type_id::create("master_agent", this);
        endfunction

    endclass

    class apb_test extends uvm_test;
        `uvm_component_utils(apb_test)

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
            apb_seq seq;
            phase.raise_objection(this);
            wait (env.vif.PRESET_N === 1'b1);
            seq = apb_seq::type_id::create("seq", this);
            if ($test$plusargs("MATMUL_PRINT_SEQ"))
                seq.print();
            `uvm_info("APB_SEQ_START", $sformatf("Starting %s on %s", seq.get_type_name(),
                      env.master_agent.m_sequencer.get_full_name()), UVM_HIGH)
            seq.start(env.master_agent.m_sequencer);
            phase.drop_objection(this);
        endtask
    endclass
endpackage
