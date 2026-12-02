package apb_env_pkg;
    import uvm_pkg::*;
    import apb_master_pkg::*;
    `include "uvm_macros.svh"
    `include "apb_driver.svh"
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
            cfg.is_active = UVM_ACTIVE;
            uvm_config_db#(apb_master_config)::set(this, "master_agent*", "apb_master_config", cfg);
            uvm_config_db#(virtual apb_if)::set(this, "master_agent.*", "apb_vif", vif);
            apb_master_driver::type_id::set_inst_override(apb_driver::get_type(),
                "master_agent.m_apb_master_driver", this);
            master_agent = apb_master_agent::type_id::create("master_agent", this);
        endfunction

    endclass

    `include "apb_test.svh"
endpackage
