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
