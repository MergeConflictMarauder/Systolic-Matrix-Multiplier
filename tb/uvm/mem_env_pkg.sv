package mem_env_pkg;
    import uvm_pkg::*;
    import apb_env_pkg::matmul_apb_env;
    import mem_pkg::*;
    `include "uvm_macros.svh"

    class matmul_mem_env extends matmul_apb_env;
        `uvm_component_utils(matmul_mem_env)

        mem_agent a_agent, b_agent, c_agent;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            uvm_config_db#(mem_mode_e)::set(this, "a_agent", "mode", READ);
            uvm_config_db#(mem_mode_e)::set(this, "b_agent", "mode", READ);
            uvm_config_db#(mem_mode_e)::set(this, "c_agent", "mode", WRITE);

            a_agent = mem_agent::type_id::create("a_agent", this);
            b_agent = mem_agent::type_id::create("b_agent", this);
            c_agent = mem_agent::type_id::create("c_agent", this);
        endfunction
    endclass
endpackage
