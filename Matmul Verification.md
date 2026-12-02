# Matmul Verification

---

## General notes:

In this project, you will be verifying the systolic matrix multiplier using UVM. You will develop UVM agents for the various interfaces of the systolic matrix multiplier. You will write sequences for the various interfaces. 

You don’t need to use the enhanced design with FP units, but you do need the design with an APB slave inside and an APB interface on it. You should use the 8x8 systolic matrix multiplier.

> Config_DB vs Resource_DB: The data structure is the same. Just the API is different. Some people prefer uvm_config_db, whereas some people prefer uvm_resource_db

> UVM testbench hierarchy:
> Just like there is a module/instance hierarchy on the design side and you can use XMRs to refer to signals like: `testbench.top.instA.instB.signal`.
> Similarly, there is a testbench component hierarchy on the UVM testbench side (created at time t=0 during the build phase) and you can use strings like the one below: `uvm_test_top.envA.agentA.monA`
> in uvm_resource_db or uvm_config_db function calls.
> You can refer to functions/members using the normal object handles and method/variable names: 
`env.agentA.read()` 

---

## <u>Part #1: Incorporate APB agent</u>

In this part, you will verify the matmul with APB control interface (Don’t worry if your DUT doesn’t have the FP units; we only need the APB changes.)

Instead of driving the APB interface using SV tasks, you will use a UVM agent and sequence.

### Tasks:

1. **Set up the testbench and environment:**

    i. Download the APB Verification IP (VIP) from this Github repo: https://github.com/asveske/apb_vip/tree/master (downloaded as folder name `apb_vip-master`)
    
        - This codebase has a master and a slave agent, and the testbench they have provided doesn’t have a DUT. The master agent talks to the slave agent on the APB interface. The master agent is basically performing the role that a CPU would perform in the SoC. The agent is helping us do unit-level verification of the matrix multiplier accelerator unit.
        - Your design has an APB slave inside it. So, you won’t use the slave agent from this codebase. You will only need the master agent. You will use the `apb_master_pkg.sv`.
        - Note that the driver asks the sequencer for transactions. The sequencer doesn’t keep pushing transactions into the driver. Think of why that is.

    ii. Create a testbench that instantiates an APB interface and connect it to the DUT. You can start from the `tb/testbench.sv` file in this codebase and modify it.

    iii. Create a UVM environment (extending from `uvm_env`) that will house the APB master agent. You can use the `matmul_apb_env` class in `tb/uvm/apb_env_pkg.sv` as a starting point and modify it.

2. **Write an APB sequence**

    i. Create a new sequence that extends from `uvm_sequence`.

    ii. This sequence will first send APB write transactions to program the addresses and strides, and then write to the "start" register inside your DUT.

    iii. Then it will send read transactions that will poll for the “done” register inside your DUT (inside a loop waiting for done signal to be HIGH).
    
    iv. Add `uvm_info() prints in this sequence to print what's going on per transaction.

3. **Create a test:**

    i. Create a UVM test (extending from `uvm_test`) that will instantiate the environment and start this sequence. You can use the `matmul_apb_test` class in `tb/uvm/apb_env_pkg.sv` as a starting point and modify it.

4. **Add debug features**
    
    Look through the link below. This link provides various debug features for debugging UVM testbenches.
    
    `https://ignitarium.com/top-uvm-debugging-hacks-that-will-transform-your-workflow/`
    
    Now, make changes to your code or command line to do the following one by one: 
    
    - Print the UVM testbench topology
    - Enable the config/resource database print
    - Add a .print() on any component (say your env)
    - Add a .print() on any object (say, the transactions in your sequence)
    - Print the objection trace
    - Print the phase trace
    - Change UVM verbosity (to UVM_HIGH)

> Note: In this part, no changes are to be made to the mechanism of configuring the RAMs with matrices A and B, and no changes will be made to the mechanism of checking matrix C.

> The given APB agent drives and samples things are posedge. You may want to change that to negedge (because our DUT works at posedge).


---

## <u>Part #2: Write and incorporate memory interface agents</u>

In this part, you will create custom UVM agents to model the memories that interface with the DUT.

### Tasks:

1. **Modify the DUT:**

    i. The DUT for this part of the project will be slightly different. This DUT will not have the memory (RAM) blocks instantiated inside it.

    ii. For creating this DUT, create a new hierarchy that just has the matmul and the APB block. The raw memory interfaces will be exposed to the top-level of the DUT. 

    iii.  This DUT will have 4 main interfaces:

        - APB interface
        - Matrix A interface (a_data, a_addr, a_mem_access, clk, reset)
        - Matrix B interface (b_data, b_addr, b_mem_access, clk, reset)
        - Matrix C interface (c_data_out, c_addr, c_data_available, clk, reset)
    
    > We will modify the DUT some more. `a_mem_access` and `b_mem_access` are internal signals in the DUT. Please pull out these two signals to the top-level of the DUT. These signals will serve as the enable signals on the memory read interfaces. The signal `c_data_available` will serve as the enable signal on the memory write interface. This signal is already exposed to the top-level of the DUT.
    
    Matrix A, matrix B, and matrix C interfaces can have the same definition. This interface will have signals: addr, data, enable, clock, and reset. It’ll just be instantiated thrice.
    
2. **Design a memory slave agent:** 

    i. Design a UVM agent for the memory interfaces that acts like a slave. The matmul acts as a master on these interfaces. 

    ii. We are expecting only these: interface, defines, seq_item, driver, sqr, sequence, agent, pkg. You do not need to create monitors or cfg etc. 

    iii. The agent just needs to act like a memory and will respond with the right data (matrix A and B) or write the result into the memory (matrix C).

    iv. To differentiate between the behavior of the various instances of this agent (read vs write), you will add a parameter in the agent. This parameter will be configured using the `uvm_config_db` or `uvm_resouce_db`.

    v. For the agents connected to Matrix A and Matrix B interfaces, this parameter will be configured to “READ”, and for the agent connected to the Matrix C interface, this parameter will be configured to “WRITE”.

    vi. These agents will have a memory model in them.  The memory model will be populated by your test (see instructions later). 

        - You can use any array style you prefer. One option is associative array using a syntax similar to:`bit [31:0] mem_model[*];` 

    vii. For the READ agent, the driver should respond to read requests from the DUT by looking up the address in its memory model and drive the data onto the interface.

    viii. For the WRITE agent, the driver should see write requests from the DUT and update its internal memory model with this data.
    
    Pseudocode for the run_phase of the driver is shown below:
    
    ```makefile
    task run_phase(uvm_phase phase);
      super.run_phase(phase);
      init_signals();
      wait_for_reset();
      get_and_drive();
    endtask
    
    task get_and_drive();
      forever begin
        @(posedge vif.enable);
        tr = ...::type_id::create(...);
        seq_item_port.get_next_item(tr);
        if (mode == WRITE) begin
          mem[vif.addr] <= vif.data;
          tr.data <= vif.data;
          tr.addr <= vif.addr;
          tr.dir <= WRITE;
        end
        else begin
          vif.data <= mem[vif.addr]; 
          tr.data <= vif.data;
          tr.addr <= vif.addr;
          tr.dir <= READ;
        end
        seq_item_port.item_done();
      end
    endtask     
    ```
    
3. **Write slave sequences:**

    i. These memory agents are slave agents with no blocking capabilities. The sequencer will always return a `seq_item` to the driver immediately. Write a simple slave sequence with a forever loop that is always ready to respond to the DUT. Here’s the code that you will use:

```cpp
    task body();
        forever begin
            tr = ....type_id::create("tr",,get_full_name());
            start_item();
            finish_item();
        end
    endtask: body
```

4. **Define the environment:**

    i. Create a new testbench environment that instantiates the 4 agents (1 APB master agent and 3 memory slave agents, one for each matrix).
5. **Create a test:**
 
    i. Write a test extending from `uvm_test` that has:
    
        - 3 variables for A, B, and C matrices. 
    
    ii. In the build phase of this test, create the environment and:
    
        - Randomize the A and B matrices and calculate the expected matrix C. 
    
    iii. In the configure phase, configure the matrix values into the memory models inside the agents.
    
        - You can reach to the memory models in each agent using handles (env.agent.mem).
        - An alternative is to use config_db or resource_db. You can `set` the memory model from the test, and `get` it inside the agents. This will avoid using handles.
    
    iv. In the run phase, start multiple sequences or use a virtual sequence that starts multiple sequences. This sequence should perform the following actions:
    
        - Start an APB sequence (this will configure the registers in the APB slave in the DUT, and end with asserting the “start” bit).
        - Start the sequences on the Matrix A interface agent’s sequencer, the Matrix B interface agent’s sequencer, and the Matrix C interface agent’s sequencer.
        - Start an APB sequence (that will poll for the “done” bit).
    
    v. After the done bit is asserted, check the memory model of the Matrix C agent (using code, not by viewing waves) to ensure the results written by the DUT match your expected Matrix C. Call `uvm_info and `uvm_error accordingly.
    
    vi. In the testbench, instantiate the DUT, instantiate the interfaces, and call uvm’s `run_test()`

> Note that some of the sequences have forever loops inside them. So, use fork-join, fork-join_none, etc. statements.

> Read about virtual sequences here:
- `https://www.chipverify.com/uvm/uvm-virtual-sequence`
- `https://www.chipverify.com/uvm/uvm-virtual-sequencer`

> config_db and resource_db usage can get complicated. There are many resources available online for help. Here are a couple of links.
- `https://thetechieblog.com/uvm/difference-between-uvm_config_db-and-uvm_resource_db/`
- `https://www.chipverify.com/uvm/uvm-config-db-examples`


---

## <u>Part #3: Checker/Assertion Reuse</u>

In this part, you will add checkers/assertions to your testbench to automatically check for correct behavior of the DUT. You will showcase reuse from a unit-level DUT (processing_element) to the top-level DUT (matrix multiplier). Assume the unit-level DUT is the processing_element unit. 

### Tasks:

1. Write top-level assertions:

    i. Several assertions are present in the APB agent interface we have given you. You can read them.

    ii. Write any 4 assertions for your DUT that check the behavior of the DUT. Here is an example:
        
        - After `start_mat_mul` is asserted, the `c_data_available` should be asserted N cycles later

2. Write a checker or assertions for the processing_element unit and reuse it at the matrix multiplier level. Do ONE of the following:

    i. Write a checker for the processing_element unit. Check that the output of the processing_element is as expected.

        - Reuse this checker at the top-level (matrix multiplier). You will have 16 instances of this checker at the top level.
    
    ii. Write 4 assertions at the PE level. Some examples are provided below. Bind these assertions to the top-level. You will have 16 bindings. Search for the `bind` keyword online to find out how to use it.
    
        - `in_a` should match `out_a` after 1 cycle
        - `out_c` should have a value of `in_a` * `in_b`+ older value of `out_c` after 1 cycle
3. Inject some errors into the DUT using `force` and `release` statements from the testbench. Show atleast one assertion failing in waveforms/log file/terminal.

    i. Example syntax of injecting an error:

```makefile
module testbench;
  initial begin
    force dut.mdA.signB = 1'b0; //this is the signal the assertion was expecting to be 1
  end
endmodule    
```

---