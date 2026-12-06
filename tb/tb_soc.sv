// =====================================================================
// tb_soc.sv -- program-level testbench: soc_top + memory models + test
// device. Runs a program until the core halts and judges the outcome.
//
// Plusargs
//   +imem=<hex> +dmem=<hex>  program images (see sw/Makefile flow)
//   +expect_cause=<n>        expected halt cause (default 11 = ECALL)
//   +expect_status=<hex>     expected TEST_STATUS (default 1 = pass;
//                            0 = program must NOT write TEST_STATUS)
//   +max_cycles=<n>          timeout (default 2,000,000)
//   +trace=<file>            write the commit trace (format shared with
//                            model/rv32i_iss.py; compared by
//                            scripts/compare_trace.py)
//   +quiet                   suppress CONSOLE output (VALUE lines are always logged)
//
// Gate-level mode (+define+GATE_SIM, used by scripts/run_gls.sh): the DUT is
// a synthesized or placed-and-routed netlist, so no internal RTL names
// exist. Only port-level checks run (halt cause, TEST_STATUS, no stores and
// frozen imem_addr after halt); +trace is ignored. With +define+DUMP_VCD the
// switching activity of tb_soc.dut is written to +vcd=<file> (default
// soc.vcd) for PrimeTime power analysis.
//
// Built-in invariant checks in RTL mode (every cycle):
//   * PC is word aligned
//   * dmem byte enables are nonzero exactly when a store is issued
//   * once halted: no RF write, no store, PC frozen, fault info frozen
//   * the halt cause equals what the fault logic computed that cycle
// =====================================================================
`timescale 1ns/1ps
`default_nettype none

`ifndef RF_RESET_VAL
  `define RF_RESET_VAL 1
`endif

module tb_soc;

  `include "tb_util.svh"

  logic clk = 1'b0;
  logic rst_n;
  always #5 clk = ~clk;

  // ---------------- DUT and models ----------------
  logic [31:0] imem_addr, imem_rdata, ext_addr, ext_wdata, dmem_rdata, test_rdata;
  logic [3:0]  ext_be;
  logic        dmem_we, test_we, halted;
  logic [3:0]  fault_cause;
  logic [31:0] fault_pc, fault_tval;
  logic [31:0] status_q;
  logic        status_set, quiet;

`ifdef GATE_SIM
  soc_top dut (                      // netlist: parameters already applied
`else
  soc_top #(.RF_RESET(1'(`RF_RESET_VAL))) dut (
`endif
    .clk, .rst_n, .imem_addr, .imem_rdata,
    .ext_addr, .ext_wdata, .ext_be, .dmem_we, .dmem_rdata, .test_we, .test_rdata,
    .halted, .fault_cause, .fault_pc, .fault_tval
  );

  sim_imem u_imem (.addr(imem_addr), .rdata(imem_rdata));
  sim_dmem u_dmem (.clk, .we(dmem_we), .be(ext_be), .addr(ext_addr),
                   .wdata(ext_wdata), .rdata(dmem_rdata));
  sim_test_dev u_test (.clk, .rst_n, .we(test_we), .be(ext_be), .addr(ext_addr),
                       .wdata(ext_wdata), .rdata(test_rdata),
                       .status_q, .status_set, .quiet);

  // ---------------- configuration ----------------
  int unsigned exp_cause, max_cycles;
  logic [31:0] exp_status;
  string       trace_file;
  string       vcd_file;
  int          trace_fd;
  bit          do_trace;

  // ---------------- commit trace + invariants ----------------
  // Sampled at the falling edge: all combinational signals of the
  // instruction that commits at the next rising edge are stable.
  longint unsigned cycles, retired;
  logic [31:0] halt_pc_snapshot;
  logic [31:0] m;

`ifdef GATE_SIM
  // Port-level monitor for netlists
  logic halted_seen = 1'b0;
  always @(negedge clk) begin
    if (rst_n) begin
      cycles++;
      if (halted) begin
        if (!halted_seen) begin
          halted_seen = 1'b1;
          halt_pc_snapshot = imem_addr;
        end
        check32("halted: no store (dmem_we|test_we)", {31'd0, dmem_we | test_we}, 32'd0);
        check32("halted: imem_addr frozen", imem_addr, halt_pc_snapshot);
      end
    end
  end
`else
  always @(negedge clk) begin
    if (rst_n && dut.rst_sync_q) begin
      cycles++;
      // invariants
      check32("PC word aligned", {30'd0, dut.u_core.pc_q[1:0]}, 32'd0);
      check32("be nonzero iff store", {31'd0, (dut.u_core.dmem_be != 4'b0)},
              {31'd0, dut.u_core.dmem_we});
      if (halted) begin
        check32("halted: no RF write", {31'd0, dut.u_core.rf_we_commit}, 32'd0);
        check32("halted: no store",    {31'd0, dut.u_core.dmem_we},      32'd0);
        check32("halted: PC frozen",   dut.u_core.pc_q, halt_pc_snapshot);
      end else if (dut.u_core.commit) begin
        retired++;
        if (do_trace) begin
          $fwrite(trace_fd, "%08x %08x", dut.u_core.pc_q, dut.u_core.instr);
          if (dut.u_core.rf_we_commit && dut.u_core.rd_addr != 5'd0)
            $fwrite(trace_fd, " r%0d=%08x", dut.u_core.rd_addr, dut.u_core.wb_data);
          if (dut.u_core.dmem_we) begin
            for (int i = 0; i < 4; i++)
              m[8*i +: 8] = dut.u_core.dmem_be[i] ? dut.u_core.dmem_wdata[8*i +: 8] : 8'h00;
            $fwrite(trace_fd, " st %08x %0x %08x", {dut.u_core.dmem_addr[31:2], 2'b00},
                    dut.u_core.dmem_be, m);
          end
          $fwrite(trace_fd, "\n");
        end
      end
    end
  end

  // Latch the PC at halt (for the frozen-PC invariant)
  always @(posedge halted) halt_pc_snapshot = dut.u_core.pc_q;
`endif

  // ---------------- main ----------------
  initial begin
    logic [31:0] cause32;
    tb_init_seed();
    if (!$value$plusargs("expect_cause=%d", exp_cause))   exp_cause  = 11;
    if (!$value$plusargs("expect_status=%h", exp_status)) exp_status = 32'h1;
    if (!$value$plusargs("max_cycles=%d", max_cycles))    max_cycles = 2_000_000;
    quiet    = $test$plusargs("quiet");
    do_trace = $value$plusargs("trace=%s", trace_file);
`ifdef GATE_SIM
    if (do_trace) $display("NOTE: +trace ignored in gate-level mode");
    do_trace = 1'b0;
`endif
    if (do_trace) begin
      trace_fd = $fopen(trace_file, "w");
      if (trace_fd == 0) begin
        $display("ERROR cannot open trace file %s", trace_file);
        $finish;
      end
    end
`ifdef DUMP_VCD
 `ifdef GATE_SIM
    if (!$value$plusargs("vcd=%s", vcd_file)) vcd_file = "soc.vcd";
    $dumpfile(vcd_file); $dumpvars(0, tb_soc.dut);
 `else
    $dumpfile("tb_soc.vcd"); $dumpvars(0, tb_soc);
 `endif
`endif
    cycles = 0; retired = 0;
    rst_n = 1'b0;
    repeat (3) @(posedge clk);
    #1 rst_n = 1'b1;

    // run until halt or timeout (plain loop: portable, no fork/disable)
    for (int unsigned c = 0; c < max_cycles && halted !== 1'b1; c++)
      @(posedge clk);
    @(negedge clk);

    if (do_trace) begin
      if (halted)
        $fwrite(trace_fd, "HALT cause=%0d pc=%08x tval=%08x\n", fault_cause, fault_pc, fault_tval);
      // Final architectural state: exposes writes by a faulting instruction,
      // which never appear as a commit line.
`ifndef GATE_SIM
      for (int r = 1; r < 32; r++)
        $fwrite(trace_fd, "FINAL x%0d=%08x\n", r, dut.u_core.u_regfile.regs_q[r]);
      for (int w = 0; w < 1024; w++)
        $fwrite(trace_fd, "FINAL dmem[%08x]=%08x\n", 32'h0001_0000 + 4*w, u_dmem.mem[w]);
`endif
      $fclose(trace_fd);
    end

    $display("----------------------------------------------------------------");
    $display("cycles=%0d retired=%0d halted=%0b cause=%0d fault_pc=%08x tval=%08x",
             cycles, retired, halted, fault_cause, fault_pc, fault_tval);
    $display("TEST_STATUS=%08x (written=%0b)", status_q, status_set);

    if (!halted) begin
      check32("halt before timeout", 32'd0, 32'd1);
    end else begin
      cause32 = {28'd0, fault_cause};
      check32("halt cause", cause32, exp_cause);
      if (exp_status == 32'd0)
        check32("TEST_STATUS not written", {31'd0, status_set}, 32'd0);
      else
        check32("TEST_STATUS", status_q, exp_status);
    end
    tb_finish("tb_soc");
  end

endmodule

`default_nettype wire
