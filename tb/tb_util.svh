// =====================================================================
// tb_util.svh  --  shared self-checking helpers for all testbenches.
// `include inside a testbench module body.
//
// Conventions every testbench follows (scripts/regress.sh relies on them):
//   * exactly one line "TEST PASSED: <name> ..." or "TEST FAILED: <name> ..."
//   * +seed=<n> plusarg selects the random seed (default 1)
//   * +define+DUMP_VCD writes <tb>.vcd for GTKWave / DVE (vcd2vpd)
// =====================================================================

int unsigned n_checks = 0;
int unsigned n_errors = 0;
int unsigned seed     = 1;
integer      rng_state;          // state of the portable RNG below
localparam int unsigned MAX_ERR_PRINT = 20;

// Portable, reproducible RNG. $random(state) is IEEE 1364 and gives the
// same sequence for the same seed on VCS and Icarus. ($urandom(seed) is
// not portable: Icarus treats the argument as in/out state and leaves
// the global stream unseeded.) All testbench randomness goes through rnd().
function automatic int unsigned rnd();
  return $unsigned($random(rng_state));
endfunction

// Read +seed=<n> (default 1). Call once at time 0.
task automatic tb_init_seed();
  if (!$value$plusargs("seed=%d", seed)) seed = 1;
  rng_state = seed;
  $display("[%0t] seed = %0d", $time, seed);
endtask

// Compare and count. 'what' identifies the check in the log.
task automatic check32(input string what, input logic [31:0] got,
                       input logic [31:0] exp);
  n_checks++;
  if (got !== exp) begin
    n_errors++;
    if (n_errors <= MAX_ERR_PRINT)
      $display("[%0t] ERROR %s: got 0x%08h expected 0x%08h", $time, what, got, exp);
  end
endtask

task automatic tb_finish(input string name);
  if (n_errors == 0 && n_checks > 0)
    $display("TEST PASSED: %s (%0d checks, seed %0d)", name, n_checks, seed);
  else
    $display("TEST FAILED: %s (%0d errors / %0d checks, seed %0d)",
             name, n_errors, n_checks, seed);
  $finish;
endtask

// Random 32-bit operand biased toward corner values (~30% of draws).
// (Lookup written as a case so that Icarus, which lacks array literals,
//  can run the same testbenches as VCS.)
function automatic logic [31:0] corner_value(int unsigned i);
  case (i % 10)
    0: return 32'h0000_0000;  1: return 32'h0000_0001;
    2: return 32'hFFFF_FFFF;  3: return 32'h8000_0000;
    4: return 32'h7FFF_FFFF;  5: return 32'h8000_0001;
    6: return 32'h0000_001F;  7: return 32'h0000_0020;
    8: return 32'hFFFF_FFFE;  default: return 32'h5555_5555;
  endcase
endfunction

function automatic logic [31:0] rand_operand();
  if ((rnd() % 10) < 3) return corner_value(rnd());
  return rnd();
endfunction
