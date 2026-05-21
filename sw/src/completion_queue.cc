#include "completion_queue.h"

#include "config.h"
#include "logger.h"
#include "unistd.h"
#include "utils.h"
#include <iostream>
#include <boost/iostreams/filtering_streambuf.hpp>
#include <boost/iostreams/copy.hpp>
#include <boost/iostreams/filter/gzip.hpp>
#include <sstream>
#include <bitset>
#include <cstdlib>
// #define COMPRESS true

namespace dagger {

CompletionQueue::CompletionQueue() : rpc_client_id_(0), stop_signal_(0) {}

CompletionQueue::CompletionQueue(size_t rpc_client_id, volatile char* rx_buff,
                                 size_t mtu_size_bytes)
    : rpc_client_id_(rpc_client_id), stop_signal_(0) {
  // Allocate RX queue
  rx_queue_ = RxQueue(rx_buff, mtu_size_bytes, cfg::nic::l_rx_queue_size);
  rx_queue_.init();
}

CompletionQueue::~CompletionQueue() {}

void CompletionQueue::bind() {
  stop_signal_ = 0;
  thread_ = std::thread(&CompletionQueue::_PullListen, this);
}

void CompletionQueue::unbind() {
  stop_signal_ = 1;
  thread_.join();
  FRPC_INFO("Completion queue is unbound from RPC client %d\n", rpc_client_id_);
}

void CompletionQueue::_PullListen() {
  FRPC_INFO("Completion queue is bound to RPC client %d\n", rpc_client_id_);

  volatile RpcPckt* resp_pckt;

  while (stop_signal_ == 0) {
    // wait response
    uint32_t rx_rpc_id;
    resp_pckt =
        reinterpret_cast<volatile RpcPckt*>(rx_queue_.get_read_ptr(rx_rpc_id));
// && (int)(((resp_pckt)->argv)[0]) == 0
    uint64_t start_polling = dagger::utils::rdtsc();

    while (
        (resp_pckt->hdr.ctl.valid == 0 || resp_pckt->hdr.rpc_id == rx_rpc_id)  &&
        !stop_signal_)
      ;
    uint64_t end_polling = dagger::utils::rdtsc();
    if (stop_signal_) continue;

    rx_queue_.update_rpc_id(resp_pckt->hdr.rpc_id);
    // std::cout << "[CQ]\t" << rx_rpc_id << "\t" << start_polling << "\t" << end_polling << "\n";

    // std::cout << resp_pckt->hdr.rpc_id << std::endl;
    // if (resp_pckt->hdr.rpc_id % 4 != 0)
    // FRPC_INFO("got response %d\n", resp_pckt->hdr.rpc_id >> 16);
    // for (int i = 0; i < 1; ++i) {
    //   std::cout << "DEBUG: recv packet: ********* "
    //       << "\n hdr.ctl.req_type: " << (int)((resp_pckt +
    //       i)->hdr.ctl.req_type)
    //       << "\n hdr.ctl.valid: " << (int)((resp_pckt +
    //       i)->hdr.ctl.valid)
    //       << "\n hdr.argl: " << (int)((resp_pckt + i)->hdr.argl)
    //       << "\n hdr.c_id: " << (int)((resp_pckt + i)->hdr.c_id)
    //       << "\n hdr.rpc_id: " << std::hex << (int)((resp_pckt + i)->hdr.rpc_id) << std::dec
    //       << "\n hdr.fn_id: " << (int)((resp_pckt + i)->hdr.fn_id)
    //       << "\n argv: ";
    //   for (int j=0; j<cfg::sys::cl_size_bytes - rpc_header_size_bytes;
    //   ++j) {
    //       std::cout << std::bitset<8>((int)(((resp_pckt + i)->argv)[j])) << " ";
    //   }
    //   std::cout << "\n **************** " << std::endl;
    // }
    #if COMPRESS
    RpcPckt* rcvd = new RpcPckt;
    memcpy(rcvd, const_cast<RpcPckt*>(resp_pckt), sizeof(RpcPckt));

      if ((int)(resp_pckt->hdr.argl) > 0){
          std::stringstream value;

        for (int j = 0; j < (int)resp_pckt->hdr.argl; j++ ) {
          // std::cout << std::hex << static_cast<unsigned int>(static_cast<unsigned char>(rcvd->argv[j])) << " ";
          value << reinterpret_cast<char *>(rcvd->argv)[j];
        }
        // std::cout << std::dec << std::endl;
        // value << reinterpret_cast<char *>(resp_pckt->argv);
        // for (char ch : value.str() ) {
        //   std::cout << std::hex << static_cast<unsigned int>(static_cast<unsigned char>((ch))) << " ";
        //   // value << reinterpret_cast<char *>(resp_pckt->argv)[i]
        // }
        // std::cout << std::dec << std::endl;
        // std::cout << value.str() << std::endl;
        // std::string str_val( static_cast<const char *>(resp_pckt->argv));
        // value << str_val;
        // std::string str_value = value.str();
        // reverse(str_value.begin(), str_value.end());
        std::stringstream decomp_val;
        boost::iostreams::filtering_streambuf<boost::iostreams::input> in;
        in.push(boost::iostreams::gzip_decompressor());
        in.push(value);
        // std::cout << in << std::endl;

        boost::iostreams::copy(in, decomp_val);
        std::string args = decomp_val.str();
        // std::cout << "here2" << std::endl;

        // memcpy(req_pckt_1+i, &args, 52);
        // std::cout << args.size() << std::endl;
        // for (int i = 0; i < args.size() && i < 52; i++) {
        //   // std::cout << std::dec << i << std::endl;
        //   (rcvd)->argv[i] = (uint8_t)args.c_str()[i];
        //   std::cout << std::hex << static_cast<unsigned int>(static_cast<unsigned char>((args.c_str()[i]))) << " ";
        // }
        // for(int i = args.size(); i < 52; i++) {
        //   (req_pckt_1 + i)->argv[i] = 0;
        // }
        std::cout << std::dec << std::endl;
        std::cout << "fn id = " << resp_pckt->hdr.fn_id << std::endl;
      }
  #endif
  #if ADD_HOPS
  uint64_t target = 0;

  uint64_t start_time = dagger::utils::rdtsc();

  float r = static_cast <float> (rand()) / static_cast <float> (RAND_MAX);
  if (r < 0.215) {
    target = 1;
  } else if (r < 0.49) {
    target = 2;
  } else if (r < 0.596) {
    target= 3;
  } else if (r < 0.72) {
    target = 4;
  } else if (r < 0.77) {
    target = 5;
  } else if (r < 0.93) {
    target = 6;
  } else if (r < 0.955) {
    target = 7;
  } else if (r < 0.97) {
    target = 8;
  } else if (r < 0.98) {
    target = 9;
  } else{
    target = 10;
  }
  r = static_cast <float> (rand()) / static_cast <float> (RAND_MAX);
  if (r < 0.347) {
    target += 1;
  } else if (r < 0.809) {
    target += 2;
  } else if (r < 0.896) {
    target += 3;
  } else if (r < 0.932) {
    target += 4;
  } else if (r < 0.969) {
    target += 5;
  } else if (r < 0.982) {
    target += 6;
  } else if (r < 0.95) {
    target += 7;
  } else if (r < 0.999) {
    target += 8;
  } else{
    target += 9;
  }
  // uint64_t start_time = dagger::utils::rdtsc();
  target = target * 2.4*1000*4*0.75;
  
  while(dagger::utils::rdtsc()-start_time < target);
  // std::cout << " waited for " << (dagger::utils::rdtsc() - start_time)/4000 << std::endl;
  #endif

  cq_lock_.lock();

#ifdef PROFILE_LATENCY
    // Record latency:
    // the RPC definition should contain a 64-bit integer as the first entry
    // e.g.
    // message Msg {
    //    int64 timestamp;
    // }
    // and it should be written with the current time stamp on the client when
    // issuing the request.
    uint32_t issuing_timestamp =
        *reinterpret_cast<volatile uint32_t*>(resp_pckt->argv);
    timestamps_.push_back(static_cast<uint32_t>(dagger::utils::rdtsc()));
#endif

    // Append to queue
    // TODO: there is a potential optimization here:
    //       the NIC hardware can directly write to this queue without
    //       the needs to explicitly copy data
    cq_.push_back(*const_cast<RpcPckt*>(resp_pckt));

    cq_lock_.unlock();
  }
}

size_t CompletionQueue::get_number_of_completed_requests() const {
  return cq_.size();
}

RpcPckt CompletionQueue::pop_response() {
  auto res = cq_.back();

  cq_lock_.lock();
  cq_.pop_back();
  cq_lock_.unlock();

  return res;
}

void CompletionQueue::clear_queue() { cq_.clear(); }

#ifdef PROFILE_LATENCY

void CompletionQueue::register_rpc(uint32_t ts) {
  send_times.push_back(ts);
}

std::vector<uint32_t>& CompletionQueue::get_latency_records()  {
  for(int i = 0; i < timestamps_.size(); i++) {
    if (i < send_times.size()) {
      end_to_end.push_back(timestamps_.at(i) - send_times.at(i));
      std::cout << timestamps_.at(i)  << "\t" << send_times.at(i) << std::endl;
    }
  }
  return end_to_end;
}

void CompletionQueue::clear_latency_records() { timestamps_.clear();
  end_to_end.clear();
  send_times.clear();
 }
#endif

}  // namespace dagger
