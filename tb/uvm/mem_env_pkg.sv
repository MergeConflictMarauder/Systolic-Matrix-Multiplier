package mem_env_pkg;
    import uvm_pkg::*;
    import apb_env_pkg::apb_env;
    import mem_pkg::*;
    `include "uvm_macros.svh"

    // Adds two read memories (A and B) and one write memory (C) to the APB environment.
    class mem_env extends apb_env;
        `uvm_component_utils(mem_env)

        mem_agent a_agent;
        mem_agent b_agent;
        mem_agent c_agent;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        local function mem_agent create_agent(
            string instance_name,
            mem_operation mode
        );
            mem_agent agent;
            uvm_config_db#(mem_operation)::set(this, instance_name, "mode", mode);
            agent = mem_agent::type_id::create(instance_name, this);
            return agent;
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            // The top-level testbench supplies each agent's virtual interface.
            a_agent = create_agent("a_agent", MEM_READ);
            b_agent = create_agent("b_agent", MEM_READ);
            c_agent = create_agent("c_agent", MEM_WRITE);
        endfunction
    endclass
endpackage
