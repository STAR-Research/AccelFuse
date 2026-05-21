// Author: 
//
// Module Name :    reassembly_buffer
// Project :        F-NIC
// Description :    

`include "cpu_if_defs.vh"
`include "nic_defs.vh"

`include "connection_manager.sv"
// `define COMPRESS

module reassembly_buffer
    #(
        parameter NIC_ID = 0
    )
    (
    input logic clk,
    input logic reset,

    // // Control
    // input logic initialize,

    // Inputs from RPC unit
    input logic   rpc_valid_in,
    input RpcIf   rpc_in,

    // Outputs to CPU
    output logic  rpc_valid_out,
    output RpcIf  rpc_out,

    output logic rpc_ready,
    input logic rpc_timer,

    // Status
    output logic initialized,
    output logic error
    );

    logic [5*$bits(RpcPckt)-1:0] rpc_0;
    logic [5*$bits(RpcPckt)-1:0] rpc_1;
    logic [5*$bits(RpcPckt)-1:0] rpc_2;
    logic [5*$bits(RpcPckt)-1:0] rpc_3;
    logic [5*$bits(RpcPckt)-1:0] rpc_4;
    
    logic [$bits(RpcPckt)-1:0] rpc_0_curr;
    logic [$bits(RpcPckt)-1:0] rpc_1_curr;
    logic [$bits(RpcPckt)-1:0] rpc_2_curr;
    logic [$bits(RpcPckt)-1:0] rpc_3_curr;
    logic [$bits(RpcPckt)-1:0] rpc_4_curr;

    logic [2:0] rpc_0_tail;
    logic [2:0] rpc_1_tail;
    logic [2:0] rpc_2_tail;
    logic [2:0] rpc_3_tail;
    logic [2:0] rpc_4_tail;

    logic [2:0] rpc_0_head;
    logic [2:0] rpc_1_head;
    logic [2:0] rpc_2_head;
    logic [2:0] rpc_3_head;
    logic [2:0] rpc_4_head;

    logic [5*$bits(RpcPckt)-1:0] rpc_0_mask;
    logic [5*$bits(RpcPckt)-1:0] rpc_1_mask;
    logic [5*$bits(RpcPckt)-1:0] rpc_2_mask;
    logic [5*$bits(RpcPckt)-1:0] rpc_3_mask;
    logic [5*$bits(RpcPckt)-1:0] rpc_4_mask;

    logic rpc_0_valid;
    logic rpc_1_valid;
    logic rpc_2_valid;
    logic rpc_3_valid;
    logic rpc_4_valid;
    
    assign rpc_0_valid = (rpc_0_tail == 3'd5) | (rpc_0_head > 3'd0 & rpc_0_head < 3'd5);
    assign rpc_1_valid = (rpc_1_tail == 3'd5) | (rpc_1_head > 0 & rpc_1_head < 5);
    assign rpc_2_valid = (rpc_2_tail == 3'd5) | (rpc_2_head > 0 & rpc_2_head < 5);
    assign rpc_3_valid = (rpc_3_tail == 3'd5) | (rpc_3_head > 0 & rpc_3_head < 5);
    assign rpc_4_valid = (rpc_4_tail == 3'd5) | (rpc_4_head > 0 & rpc_4_head < 5);

    assign rpc_0_mask = (~(2560'b0)) << ((5-rpc_0_tail)*$bits(RpcPckt));
    assign rpc_1_mask = (~(2560'b0)) << ((5-rpc_1_tail)*$bits(RpcPckt));
    assign rpc_2_mask = (~(2560'b0)) << ((5-rpc_2_tail)*$bits(RpcPckt));
    assign rpc_3_mask = (~(2560'b0)) << ((5-rpc_3_tail)*$bits(RpcPckt));
    assign rpc_4_mask = (~(2560'b0)) << ((5-rpc_4_tail)*$bits(RpcPckt));

    assign rpc_0_curr = (rpc_0 >> ((4-rpc_0_head)*$bits(RpcPckt)));
    assign rpc_1_curr = (rpc_1 >> ((4-rpc_1_head)*$bits(RpcPckt)));
    assign rpc_2_curr = (rpc_2 >> ((4-rpc_2_head)*$bits(RpcPckt)));
    assign rpc_3_curr = (rpc_3 >> ((4-rpc_3_head)*$bits(RpcPckt)));
    assign rpc_4_curr = (rpc_4 >> ((4-rpc_4_head)*$bits(RpcPckt)));

    assign rpc_ready = 1'b1;
    // assign rpc_valid_out = rpc_0_valid | rpc_1_valid | rpc_2_valid | rpc_3_valid | rpc_4_valid;

    // =============================================================
    // Serializers
    // =============================================================
    // Serialization
    typedef enum {  Ingress,
                    SetupInput,
                    StartKernels,
                    InputOutput,
                    Egress,
                    Reset,
                    CheckFinish,    
                    WriteFinish} ProcessingStates;



    
    // Deserialization
    always_ff @(posedge clk) begin
        // Init vals
        rpc_valid_out <= 0;


        if (rpc_valid_in) begin
            // deserialize as request
            // $display("NIC%d::RPC DeSerializing rpc %p", NIC_ID, network_rx_in.payload[$bits(RpcPckt)-1:0]);

            // ct_net_in.net_addr <= network_rx_in.addr_tpl;
            // First, need to identify which flow this belongs to
            // We can do this with the rpc flow id
            case (rpc_in.flow_id)
                0: begin
                    if (~rpc_0_valid) begin
                        rpc_0 <= (rpc_0 & rpc_0_mask) | (rpc_in.rpc_data << (4-rpc_0_tail)*$bits(RpcPckt));
                        rpc_0_tail <= rpc_0_tail + 1;
                        rpc_0_head <= 0;

                    end
                end
                1: begin
                    if (~rpc_1_valid) begin
                        rpc_1 <= (rpc_1 & rpc_1_mask) | (rpc_in.rpc_data << (4-rpc_1_tail)*$bits(RpcPckt));
                        rpc_1_tail <= rpc_1_tail + 1;
                        rpc_1_head <= 0;

                    end

                end

                2: begin
                    rpc_2 <= (rpc_2 & rpc_2_mask) | (rpc_in.rpc_data << (4-rpc_2_tail)*$bits(RpcPckt));
                    rpc_2_tail <= rpc_2_tail + 1;
                    rpc_2_head <= 0;
                end

                3: begin
                    rpc_3 <= (rpc_3 & rpc_3_mask) | (rpc_in.rpc_data << (4-rpc_3_tail)*$bits(RpcPckt));
                    rpc_3_tail <= rpc_3_tail + 1;
                    rpc_3_head <= 0;

                end
                4: begin
                    rpc_4 <= (rpc_4 & rpc_4_mask) | (rpc_in.rpc_data << (4-rpc_4_tail)*$bits(RpcPckt));
                    rpc_4_tail <= rpc_4_tail + 1;
                    rpc_4_head <= 0;
                end
            endcase

            // {argv, hdr} <= network_rx_in.payload[$bits(RpcPckt)-1:0];
            // stuckTime <= 'd0;
            // csr_ring_root_avs_read <= 1'b1;
            // backpressure
        end 
        
        //output logic
        if (rpc_0_valid) begin
            rpc_out.flow_id <= 0;
            rpc_out.rpc_data <= rpc_0_curr;
            rpc_out.rpc_data.hdr.ctl.valid <= 1'b1;
            rpc_0_head <= rpc_0_head + 1;
            rpc_0_tail <= 0;
            rpc_valid_out <= 1;
        end else if (rpc_1_valid) begin
            rpc_out.flow_id <= 1;
            rpc_out.rpc_data <= rpc_1_curr;
            rpc_1_head <= rpc_1_head + 1;
            rpc_1_tail <= 0;
            rpc_valid_out <= 1;
        end else if (rpc_2_valid) begin
            rpc_out.flow_id <= 2;
            rpc_out.rpc_data <= rpc_2_curr;
            rpc_2_head <= rpc_2_head + 1;
            rpc_2_tail <= 0;
            rpc_valid_out <= 1;
        end else if (rpc_3_valid) begin
            rpc_out.flow_id <= 3;
            rpc_out.rpc_data <= rpc_3_curr;
            rpc_3_head <= rpc_3_head + 1;
            rpc_3_tail <= 0;
            rpc_valid_out <= 1;
        end else if (rpc_4_valid) begin
            rpc_out.flow_id <= 4;
            rpc_out.rpc_data <= rpc_4_curr;
            rpc_4_head <= rpc_4_head + 1;
            rpc_4_tail <= 0;
            rpc_valid_out <= 1;
        end


        if (!rpc_0_valid) begin
            rpc_0_head <= 0;
        end
        if (!rpc_1_valid) begin
            rpc_1_head <= 0;
        end
        if (!rpc_2_valid) begin
            rpc_2_head <= 0;
        end
        if (!rpc_3_valid) begin
            rpc_3_head <= 0;
        end
        if (!rpc_4_valid) begin
            rpc_4_head <= 0;
        end






        if (reset) begin
            // ct_net_in.valid   <= 1'b0;
            rpc_0 <= 0;
            rpc_1 <= 0;
            rpc_2 <= 0;
            rpc_3 <= 0;
            rpc_4 <= 0;

            rpc_0_tail <= 0;
            rpc_1_tail <= 0;
            rpc_2_tail <= 0;
            rpc_3_tail <= 0;
            rpc_4_tail <= 0;

            rpc_0_head <= 0;
            rpc_1_head <= 0;
            rpc_2_head <= 0;
            rpc_3_head <= 0;
            rpc_4_head <= 0;

            // avm_channel_id_acl_c_GzipMetadataToHuffmanPipeID_pipe_channel_write_ready <= 1'b0;
        end
    end

    // assign error = conn_setup_parsing_error |
    //                ct_error |
    //                (| device_exception_bus) |
    //             //    huffToLzValid |
    //             //    lzToByteValid |
    //             //    outpipeValid |
    //                csr_ring_root_avs_waitrequest;
    assign error = 0;


endmodule
