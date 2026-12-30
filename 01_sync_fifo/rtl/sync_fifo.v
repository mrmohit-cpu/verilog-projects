//==============================================================================
// sync_fifo.v : Synchronous (single-clock) FIFO
//------------------------------------------------------------------------------
// - Parameterized data width and depth (DEPTH must be a power of two, >= 2)
// - Synchronous, active-high reset
// - Registered read: when rd_en is accepted at clock edge N, rd_data/rd_valid
//   are valid after edge N (i.e. during cycle N+1). Latency = 1 cycle.
// - Full/empty are derived from (ADDR_W+1)-bit pointers (extra MSB = wrap bit)
// - Writes while full and reads while empty are ignored and flagged by
//   one-cycle overflow / underflow pulses.
// - Simultaneous read+write is supported in every state except where one side
//   is blocked (write blocked when full, read blocked when empty).
//==============================================================================
`timescale 1ns/1ps

module sync_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 16
)(
    input  wire                      clk,
    input  wire                      rst,        // synchronous, active high

    // write port
    input  wire                      wr_en,
    input  wire [DATA_WIDTH-1:0]     wr_data,

    // read port
    input  wire                      rd_en,
    output reg  [DATA_WIDTH-1:0]     rd_data,
    output reg                       rd_valid,   // rd_data holds a valid word

    // status
    output wire                      full,
    output wire                      empty,
    output wire [$clog2(DEPTH):0]    count,      // number of words stored
    output reg                       overflow,   // pulse: write attempted while full
    output reg                       underflow   // pulse: read attempted while empty
);

    localparam ADDR_W = $clog2(DEPTH);

    // Parameter sanity check (simulation only)
    initial begin
        if (DEPTH < 2 || (DEPTH & (DEPTH - 1)) != 0) begin
            $display("ERROR: sync_fifo DEPTH (%0d) must be a power of two >= 2", DEPTH);
            $finish;
        end
    end

    // Storage: no reset so synthesis can infer RAM (distributed or block)
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Pointers have one extra bit to distinguish full from empty
    reg [ADDR_W:0] wr_ptr;
    reg [ADDR_W:0] rd_ptr;

    // Status flags
    assign count = wr_ptr - rd_ptr;
    assign empty = (wr_ptr == rd_ptr);
    assign full  = (wr_ptr[ADDR_W] != rd_ptr[ADDR_W]) &&
                   (wr_ptr[ADDR_W-1:0] == rd_ptr[ADDR_W-1:0]);

    // Accepted operations
    wire do_write = wr_en & ~full;
    wire do_read  = rd_en & ~empty;

    // Pointer update + control flags (with reset)
    always @(posedge clk) begin
        if (rst) begin
            wr_ptr    <= {(ADDR_W+1){1'b0}};
            rd_ptr    <= {(ADDR_W+1){1'b0}};
            rd_valid  <= 1'b0;
            overflow  <= 1'b0;
            underflow <= 1'b0;
        end else begin
            if (do_write) wr_ptr <= wr_ptr + 1'b1;
            if (do_read)  rd_ptr <= rd_ptr + 1'b1;
            rd_valid  <= do_read;
            overflow  <= wr_en & full;
            underflow <= rd_en & empty;
        end
    end

    // Memory write (no reset)
    always @(posedge clk) begin
        if (do_write)
            mem[wr_ptr[ADDR_W-1:0]] <= wr_data;
    end

    // Memory read (registered output, no reset on data)
    always @(posedge clk) begin
        if (do_read)
            rd_data <= mem[rd_ptr[ADDR_W-1:0]];
    end

endmodule
