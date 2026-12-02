package mem_test_pkg;
    import uvm_pkg::*;
    import matmul_pkg::*;
    import mem_pkg::*;
    import apb_env_pkg::apb_seq;
    import mem_env_pkg::matmul_mem_env;
    `include "uvm_macros.svh"
    `include "fp8_ref_model.vh"

    class matmul_mem_test extends uvm_test;
        `uvm_component_utils(matmul_mem_test)

        localparam int N = 2 * MAT_MUL_SIZE;
        data_t a[N][N], b[N][N], expected_c[N][N];
        matmul_mem_env env;
        apb_seq start_seq;
        bit memories_loaded;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        local function data_t random_finite_fp8();
            bit sign_bit = 1'($urandom());
            bit [6:0] magnitude_bits = 7'($urandom_range(MAX_FINITE));
            return {sign_bit, magnitude_bits};
        endfunction

        function void build_phase(uvm_phase phase);
            data_t product, sum;
            logic [4:0] flags;
            super.build_phase(phase);
            env = matmul_mem_env::type_id::create("env", this);
            start_seq = apb_seq::type_id::create("start_seq", this);
            start_seq.operation = apb_seq::START_ONLY;
            foreach (a[i,j]) begin
                a[i][j] = random_finite_fp8();
                b[i][j] = random_finite_fp8();
            end
            foreach (expected_c[i,j]) begin
                sum = '0;
                for (int k = 0; k < N; k++) begin
                    ref_mult(a[i][k], b[k][j], product, flags);
                    ref_add(product, sum, sum, flags);
                end
                expected_c[i][j] = sum;
            end
        endfunction

        task configure_phase(uvm_phase phase);
            foreach (a[i,j]) begin
                int bank = i / MAT_MUL_SIZE;
                int lane = i % MAT_MUL_SIZE;
                int addr_a = start_seq.addr_a + j * start_seq.stride_a;
                int addr_b = start_seq.addr_b + j * start_seq.stride_b;
                int addr_c = start_seq.addr_c + j * start_seq.stride_c;
                // Address j selects column j of A and C, and row j of B.
                env.a_agent.driver.mem_model[bank][addr_a][lane] = a[i][j];
                env.b_agent.driver.mem_model[bank][addr_b][lane] = b[j][i];
                // A missing write must fail even if the expected byte is zero.
                env.c_agent.driver.mem_model[bank][addr_c][lane] = ~expected_c[i][j];
            end
            memories_loaded = 1;
        endtask

        local function void check_c();
            int mismatches = 0;
            foreach (expected_c[i,j]) begin
                int addr = start_seq.addr_c + j*start_seq.stride_c;
                data_t actual = env.c_agent.driver.mem_model[i/MAT_MUL_SIZE][addr][i%MAT_MUL_SIZE];
                if (actual !== expected_c[i][j]) begin
                    mismatches++;
                    `uvm_error("MATRIX_C", $sformatf("C[%0d][%0d] at word %0d: got %02h, expected %02h",
                               i, j, addr, actual, expected_c[i][j]))
                end
            end
            if (mismatches == 0)
                `uvm_info("MATRIX_PASS", $sformatf("All %0d matrix C elements matched", N*N), UVM_LOW)
        endfunction

        task run_phase(uvm_phase phase);
            mem_seq a_seq, b_seq, c_seq;
            apb_seq done_seq;
            phase.raise_objection(this);
            wait (memories_loaded && env.vif.PRESET_N === 1'b1);
            a_seq = mem_seq::type_id::create("a_seq", this);
            b_seq = mem_seq::type_id::create("b_seq", this);
            c_seq = mem_seq::type_id::create("c_seq", this);
            done_seq = apb_seq::type_id::create("done_seq", this);
            done_seq.operation = apb_seq::POLL_ONLY;

            start_seq.start(env.master_agent.m_sequencer);
            fork
                a_seq.start(env.a_agent.sequencer);
                b_seq.start(env.b_agent.sequencer);
                c_seq.start(env.c_agent.sequencer);
            join_none
            done_seq.start(env.master_agent.m_sequencer);
            check_c();
            a_seq.kill();
            b_seq.kill();
            c_seq.kill();
            phase.drop_objection(this);
        endtask
    endclass
endpackage
