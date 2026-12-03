// A read agent returns stored data; a write agent stores data produced by the DUT.
class mem_driver extends uvm_driver #(mem_transaction);
    `uvm_component_utils(mem_driver)

    virtual mem_if vif;
    mem_operation mode;

    // Indexed as [bank][word]; each word contains one packed vector of matrix elements.
    matmul_pkg::vec_t mem_model[matmul_pkg::NUM_MEM_BANKS][matmul_pkg::MEM_SIZE];
    bank_words read_words;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            @(vif.slave_cb);
            if (vif.slave_cb.reset) begin
                if (mode == MEM_READ) begin
                    read_words = '0;
                    vif.read_data <= '0;
                end
            end else if (vif.slave_cb.enable != '0) begin
                mem_transaction request;
                seq_item_port.get_next_item(request);

                request.operation = mode;
                request.enables = vif.slave_cb.enable;
                request.location = vif.slave_cb.addr;
                request.payload = '0;

                foreach (mem_model[bank]) begin
                    if (request.enables[bank]) begin
                        if (mode == MEM_READ) begin
                            read_words[bank] = mem_model[bank][request.location[bank]];
                            request.payload[bank] = read_words[bank];
                        end else begin
                            request.payload[bank] = vif.slave_cb.write_data[bank];
                            mem_model[bank][request.location[bank]] = request.payload[bank];
                        end
                    end
                end

                if (mode == MEM_READ)
                    vif.read_data <= read_words;
                seq_item_port.item_done();
            end
        end
    endtask
endclass

// Owns the sequencer and driver that together emulate one external memory.
class mem_agent extends uvm_agent;
    `uvm_component_utils(mem_agent)

    mem_operation mode;
    virtual mem_if vif;
    mem_driver driver;
    mem_sequencer sequencer;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(mem_operation)::get(this, "", "mode", mode))
            `uvm_fatal("MEM_MODE", {get_full_name(), " requires MEM_READ or MEM_WRITE mode"})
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
