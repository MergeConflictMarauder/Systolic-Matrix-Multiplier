package mem_test_pkg;
    import uvm_pkg::*;
    import matmul_pkg::*;
    import mem_pkg::*;
    import apb_env_pkg::matmul_apb_seq;
    import mem_env_pkg::matmul_mem_env;
    `include "uvm_macros.svh"
    `include "fp8_ref_model.vh"

    class matmul_mem_test extends uvm_test;
        `uvm_component_utils(matmul_mem_test)

        localparam int MATRIX_SIZE = 2 * MAT_MUL_SIZE;

        data_t matrix_a[MATRIX_SIZE][MATRIX_SIZE];
        data_t matrix_b[MATRIX_SIZE][MATRIX_SIZE];
        data_t expected_c[MATRIX_SIZE][MATRIX_SIZE];
        matmul_mem_env env;
        matmul_apb_seq start_seq;
        bit mem_ready;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        local function data_t random_finite_fp8();
            bit sign_bit = 1'($urandom());
            bit [6:0] mantissa_bits = 7'($urandom_range(MAX_FINITE));
            return {sign_bit, mantissa_bits};
        endfunction

        local function void generate_input_matrices();
            foreach (matrix_a[row, column]) begin
                matrix_a[row][column] = random_finite_fp8();
                matrix_b[row][column] = random_finite_fp8();
            end
        endfunction

        local function void calculate_expected_output();
            data_t product;
            data_t sum;
            logic [4:0] flags;

            foreach (expected_c[row, column]) begin
                sum = '0;
                for (int k = 0; k < MATRIX_SIZE; k++) begin
                    ref_mult(matrix_a[row][k], matrix_b[k][column], product, flags);
                    ref_add(product, sum, sum, flags);
                end
                expected_c[row][column] = sum;
            end
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            env = matmul_mem_env::type_id::create("env", this);
            start_seq = matmul_apb_seq::type_id::create("start_seq", this);
            start_seq.operation = matmul_apb_seq::START_ONLY;
            generate_input_matrices();
            calculate_expected_output();
        endfunction

        local function void load_reference_memories();
            foreach (matrix_a[row, column]) begin
                int bank_index = row / MAT_MUL_SIZE;
                int element_lane = row % MAT_MUL_SIZE;
                int address_a = start_seq.addr_a + column * start_seq.stride_a;
                int address_b = start_seq.addr_b + column * start_seq.stride_b;
                int address_c = start_seq.addr_c + column * start_seq.stride_c;

                // A memory word holds one element from each row in a bank.
                // Address column selects a column of A and C, but a row of B.
                env.a_agent.driver.mem_model[bank_index][address_a][element_lane] = matrix_a[row][column];
                env.b_agent.driver.mem_model[bank_index][address_b][element_lane] = matrix_b[column][row];

                // Preload the complement so a missing C write cannot accidentally pass.
                env.c_agent.driver.mem_model[bank_index][address_c][element_lane] = ~expected_c[row][column];
            end
            mem_ready = 1;
        endfunction

        task configure_phase(uvm_phase phase);
            load_reference_memories();
        endtask

        local function void check_output_matrix();
            int error_count = 0;

            foreach (expected_c[row, column]) begin
                int bank_index = row / MAT_MUL_SIZE;
                int element_lane = row % MAT_MUL_SIZE;
                int address_c = start_seq.addr_c + column * start_seq.stride_c;
                data_t actual = env.c_agent.driver.mem_model[bank_index][address_c][element_lane];

                if (actual !== expected_c[row][column]) begin
                    error_count++;
                    `uvm_error("MATRIX_C", $sformatf("C[%0d][%0d] at word %0d: got %02h, expected %02h",
                               row, column, address_c, actual, expected_c[row][column]))
                end
            end

            if (error_count == 0)
                `uvm_info("MATRIX_PASS", $sformatf("All %0d matrix C elements matched",
                          MATRIX_SIZE * MATRIX_SIZE), UVM_LOW)
        endfunction

        task run_phase(uvm_phase phase);
            mem_reactive_seq a_service_seq;
            mem_reactive_seq b_service_seq;
            mem_reactive_seq c_service_seq;
            matmul_apb_seq done_seq;

            phase.raise_objection(this);
            wait (mem_ready && env.vif.PRESET_N === 1'b1);

            a_service_seq = mem_reactive_seq::type_id::create("a_service_seq", this);
            b_service_seq = mem_reactive_seq::type_id::create("b_service_seq", this);
            c_service_seq = mem_reactive_seq::type_id::create("c_service_seq", this);
            done_seq = matmul_apb_seq::type_id::create("done_seq", this);
            done_seq.operation = matmul_apb_seq::POLL_ONLY;

            start_seq.start(env.master_agent.m_sequencer);
            fork
                a_service_seq.start(env.a_agent.sequencer);
                b_service_seq.start(env.b_agent.sequencer);
                c_service_seq.start(env.c_agent.sequencer);
            join_none

            done_seq.start(env.master_agent.m_sequencer);
            check_output_matrix();

            a_service_seq.kill();
            b_service_seq.kill();
            c_service_seq.kill();
            phase.drop_objection(this);
        endtask
    endclass
endpackage
