class mem_driver extends uvm_driver #(mem_seq_item);
    `uvm_component_utils(mem_driver)

    virtual mem_if vif;
    mem_mode_e mode;
    matmul_pkg::vec_t mem_model[2][matmul_pkg::MEM_SIZE];

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        mem_seq_item item;
        mem_bank_words_t read_words;
        forever begin
            @(vif.slave_cb);
            if (vif.slave_cb.reset) begin
                if (mode == READ) begin
                    read_words = '0;
                    vif.read_data <= read_words;
                end
                continue;
            end
            if (vif.slave_cb.enable == '0)
                continue;

            seq_item_port.get_next_item(item);
            item.dir = mode;
            item.enable = vif.slave_cb.enable;
            item.addr = vif.slave_cb.addr;
            item.data = '0;
            foreach (mem_model[bank]) begin
                if (item.enable[bank]) begin
                    if (mode == READ) begin
                        read_words[bank] = mem_model[bank][item.addr[bank]];
                        item.data[bank] = read_words[bank];
                    end else begin
                        item.data[bank] = vif.slave_cb.write_data[bank];
                        mem_model[bank][item.addr[bank]] = item.data[bank];
                    end
                end
            end
            if (mode == READ)
                vif.read_data <= read_words;
            seq_item_port.item_done();
        end
    endtask
endclass

class mem_agent extends uvm_agent;
    `uvm_component_utils(mem_agent)

    mem_mode_e mode;
    virtual mem_if vif;
    mem_driver driver;
    mem_sequencer sequencer;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(mem_mode_e)::get(this, "", "mode", mode))
            `uvm_fatal("MEM_MODE", {get_full_name(), " requires READ or WRITE mode"})
        if (!uvm_config_db#(virtual mem_if)::get(this, "", "vif", vif) || vif == null)
            `uvm_fatal("MEM_VIF", {get_full_name(), " requires a memory interface"})
        sequencer = mem_sequencer::type_id::create("sequencer", this);
        driver = mem_driver::type_id::create("driver", this);
        driver.mode = mode;
        driver.vif = vif;
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
endclass
