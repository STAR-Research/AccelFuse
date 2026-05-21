`include "cpu_if_defs.vh"
`include "nic_defs.vh"

`include "connection_manager.sv"

module gzip_header
    (
    input logic clk,
    input logic reset,

    // full gzip coming in
    input logic [7:0] gzip_in,
    input logic [15:0] gzip_len,
    input logic gzip_in_valid,
    output logic gzip_in_ready,

    // header stripped gzip coming out
    output logic [7:0] gzip_out,
    output logic gzip_out_valid,
    input logic gzip_out_ready
);

typedef enum {  MagicNumber,
  CompressionMethod,
  Flags,
  Time,
  ExtraFlags,
  OS,
  Errata,
  Filename,
  CRC,
  Comment,
  SteadyState} GzipHeaderState;

GzipHeaderState curr_state;
logic [3:0] state_counter;
logic [3:0] comp_len;

assign gzip_out_valid = curr_state == SteadyState;
assign gzip_in_ready = (curr_state != SteadyState) | gzip_out_ready;

always_ff @(posedge clk) begin
    if (reset) begin
        curr_state <= MagicNumber;
        state_counter <= 'b0;
        comp_len <= 'b0;
        gzip_out <= 'b0;
    end
    if (gzip_in_valid) begin
        case(curr_state) 
            MagicNumber: begin
                state_counter <= state_counter + 1;
                if(state_counter == 1) begin
                   curr_state <= CompressionMethod;
                   state_counter <= 0;
                   comp_len <= comp_len - 1;
                end else begin
                    comp_len <= gzip_len - 1;
                end
            end
            CompressionMethod: begin
                curr_state <= Flags;
                comp_len <= comp_len - 1;
            end
            Flags: begin
                curr_state <= Time;
                comp_len <= comp_len - 1;
            end
            Time: begin
                state_counter <= state_counter + 1;
                comp_len <= comp_len - 1;
                if (state_counter == 3) begin
                    curr_state <= ExtraFlags;
                    state_counter <= 0;
                end
            end
            ExtraFlags: begin
                curr_state <= OS;
                comp_len <= comp_len - 1;
            end
            OS: begin
                curr_state <= SteadyState;
                comp_len <= comp_len - 1;
            end
            SteadyState: begin
                if (comp_len == 0) begin
                    curr_state <= MagicNumber;
                end else if(gzip_out_ready) begin
                    comp_len <= comp_len - 1;
                end
                gzip_out <= gzip_in;
            end
            default: begin
                curr_state <= SteadyState;
                comp_len <= comp_len - 1;
            end

        endcase
    end
end

endmodule