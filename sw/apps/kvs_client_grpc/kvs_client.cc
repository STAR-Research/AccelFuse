#include <unistd.h>

#include <cassert>
#include <cinttypes>
#include <csignal>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <iterator>
#include <sstream>
#include <vector>
#include <thread>

#include "benchmark.h"
#include "rpc_call.h"
// #include "utils.h"
#include "CLI11.hpp"





/*
class KvsClient {
 public:
	CompletionQueue cq;
  explicit KvsClient(std::shared_ptr<Channel> channel)
      : stub_(KeyValueStore::NewStub(channel)) {}

  // Assembles the client's payload, sends it and presents the response back
  // from the server.
	uint32_t set(const uint32_t timestamp, const std::string& key, const std::string& value) {
    // Data we are sending to the server.
	  kvs_rpc::SetRequest request;
    request.set_key(key);
		request.set_value(value);

    // Container for the data we expect from the server.
		kvs_rpc::SetResponse reply;

    // Context for the client. It could be used to convey extra information to
    // the server and/or tweak certain RPC behaviors.
    ClientContext context;


    // Storage for the status of the RPC upon completion.
    Status status;

    std::unique_ptr<ClientAsyncResponseReader<kvs_rpc::SetResponse> > rpc(
        stub_->Asyncset(&context, request, &cq));

    // Request that, upon completion of the RPC, "reply" be updated with the
    // server's response; "status" with the indication of whether the operation
    // was successful. Tag the request with the integer 1.
    rpc->Finish(&reply, &status, (void*)1);
    void* got_tag;
    bool ok = false;
    // Block until the next result is available in the completion queue "cq".
    // The return value of Next should always be checked. This return value
    // tells us whether there is any kind of event or the cq_ is shutting down.
    GPR_ASSERT(cq.Next(&got_tag, &ok));

    // Verify that the result from "cq" corresponds, by its tag, our previous
    // request.
    GPR_ASSERT(got_tag == (void*)1);
    // ... and that the request was completed successfully. Note that "ok"
    // corresponds solely to the request for updates introduced by Finish().
    GPR_ASSERT(ok);

    // Act upon the status of the actual RPC.
    if (status.ok()) {
      return reply.status();
    } else {
      return -1;
    }
  }



 private:
  // Out of the passed in Channel comes the stub, stored here, our view of the
  // server's exposed services.
  std::unique_ptr<KeyValueStore::Stub> stub_;
};
/*
int main(int argc, char** argv) {
  // We indicate that the channel isn't authenticated (use of
  // InsecureChannelCredentials()).
	std::string target_str = "target";
  KvsClient kvs(
      grpc::CreateChannel(target_str, grpc::InsecureChannelCredentials()));
  std::string user("world");
	uint32_t reply = kvs.set(0, user, user);  // The actual RPC call!
  std::cout << "Greeter received: " << reply << std::endl;

  return 0;
}
*/

// Timeout
static constexpr size_t t_out = 1000;

// Ctl-C handler
static volatile int keepRunning = 1;

void intHandler(int dummy) {
    keepRunning = 0;
}

static void shell_loop(std::vector<KvsClient*>& rpc_clients);

int main(int argc, char* argv[]) {
    // Parse input
    CLI::App app{"KVS client"};
    size_t num_of_threads;
    app.add_option("-t, --threads", num_of_threads, "number of threads")->required();

    CLI11_PARSE(app, argc, argv);

    //dagger::RpcClientPool<dagger::RpcClient> rpc_client_pool(NIC_ADDR,
                                                        //  num_of_threads);

		std::string target_str = "target";
  	// KvsClient kvs(
   	//    grpc::CreateChannel(target_str, grpc::InsecureChannelCredentials()));

    sleep(1);

    // Provision RPC clients/threads
    // Open connections on each client
    std::vector<KvsClient*> rpc_clients;
    std::vector<std::thread> listeners;
    for (int i=0; i<num_of_threads; ++i) {
        std::string server_address("unix-abstract:grpc%00abstract");

        // KvsClient* kvs = new KvsClient(grpc::CreateChannel("0.0.0.0:3138", grpc::InsecureChannelCredentials()));
         grpc::ChannelArguments args;
         // Set the default compression algorithm for the channel.
         args.SetCompressionAlgorithm(GRPC_COMPRESS_GZIP);

        KvsClient* kvs = new KvsClient(grpc::CreateCustomChannel(server_address, grpc::InsecureChannelCredentials(), args));


        rpc_clients.push_back(kvs);
        std::thread listener(&KvsClient::AsyncCompleteRpc, rpc_clients[i]);
        listeners.push_back(std::move(listener));

        // Open connection
    }
    
    // Run interactive shell
    shell_loop(rpc_clients);

    for(int i = 0; i < num_of_threads; i++) {
        listeners[i].join();
    }
    return 0;
}

static void shell_loop(std::vector<KvsClient*>& rpc_clients) {
    std::cout << "Welcome to Dagger KVS shell" << std::endl;

    size_t batch_size = 1;
    size_t dummy_requests = batch_size - 1;

    std::cout << "Nic is configured with the batch of " << batch_size
              << ", make sure to have enough of requests to fulfill the batch"
              << std::endl;

    while (keepRunning) {
        char cmd[1000];

        std::cout << "> ";
        std::cin.getline(cmd, sizeof(cmd));

        std::istringstream iss(cmd);
        std::vector<std::string> words((std::istream_iterator<std::string>(iss)),
                                         std::istream_iterator<std::string>());

        if (words.size() < 1) {
            std::cout << "wrong comand" << std::endl;
            continue;
        }

        if (words[0] == "set") {
            // do set
            if (words.size() != 4) {
                std::cout << "wrong format of the `set` comand" << std::endl;
                continue;
            }

            int client_id = std::stoi(words[1]);
            std::string key = words[2];
            std::string value = words[3];

            if (client_id > rpc_clients.size() - 1) {
                std::cout << "client id is to high" << std::endl;
                continue;
            }

  					std::string user("world");
            uint32_t ts = static_cast<uint32_t>(rdtsc());
            rpc_clients[client_id]->set(ts, key, value);  // The actual RPC call!
            // rpc_clients[client_id]->set(set_req);

            // auto cq = rpc_clients[client_id]->get_completion_queue();

            size_t i = 0;
            int num_complete = 0;
            while(num_complete == 0 && i < t_out) {
                ++i;
                num_complete += rpc_clients[client_id]->AsyncCompleteRpc();
                usleep(1000);
            }

            if (num_complete == 0) {
                std::cout << "> set did not return anything" << std::endl;
            } else {
                std::cout << "> set returned: "
                          << rpc_clients[client_id]->set_response().status() << std::endl;
            }

        } else if (words[0] == "get") {
            // do get
            if (words.size() != 3) {
                std::cout << "wrong format of the `get` comand" << std::endl;
                continue;
            }

            int client_id = std::stoi(words[1]);
            std::string key = words[2];

            if (client_id > rpc_clients.size() - 1) {
                std::cout << "client id is to high" << std::endl;
                continue;
            }

            uint32_t ts = static_cast<uint32_t>(rdtsc());
            rpc_clients[client_id]->get(ts, key);

            size_t i = 0;
            int num_complete = 0;
            while(num_complete == 0 && i < t_out) {
                ++i;
                num_complete += rpc_clients[client_id]->AsyncCompleteRpc();
                usleep(1000);
            }

            if (num_complete == 0) {
                std::cout << "> get did not return anything" << std::endl;
            } else {
                std::cout << "> get returned: "
                          << rpc_clients[client_id]->get_response().value() << std::endl;
            }

        }/* else if (words[0] == "populate") {
            // do populate
            if (words.size() != 3) {
                std::cout << "wrong format of the `populate` comand" << std::endl;
                continue;
            }

            int client_id = std::stoi(words[1]);
            std::string dataset_path = words[2];

            if (client_id > rpc_clients.size() - 1) {
                std::cout << "client id is to high" << std::endl;
                continue;
            }

            if (batch_size > 1) {
                std::cout << "Dagger is configured with the batch size of " << batch_size
                          << ", the shell will add " << dummy_requests
                          << " dummy requests in each call" << std::endl;

                for(size_t i=0; i<dummy_requests; ++i) {
                    GetRequest get_req;
                    get_req.timestamp = static_cast<uint32_t>(dagger::utils::rdtsc());
                    sprintf(get_req.key, "");
                    rpc_clients[client_id]->get(get_req);
                    usleep(1000);
                }
            }

            PopulateRequest popul_req;
            sprintf(popul_req.dataset, dataset_path.c_str());
            rpc_clients[client_id]->populate(popul_req);

            auto cq = rpc_clients[client_id]->get_completion_queue();

            size_t i = 0;
            while(cq->get_number_of_completed_requests() < batch_size && i < t_out*60) {
                ++i;
                usleep(1000);
            }

            if (cq->get_number_of_completed_requests() < batch_size) {
                std::cout << "> populate did not return anything" << std::endl;
            } else {
                if (batch_size == 1) {
                    std::cout << "> populate returned: "
                              << reinterpret_cast<PopulateResponse*>(cq->pop_response().argv)->status << std::endl;
                }
            }

        } */else if (words[0] == "benchmark") {
            // do benchmark
            if (benchmark(rpc_clients, words) != 0) {
                std::cout << "benchmark failed" << std::endl;
                continue;
            } else {
                std::cout << "benchmark finished" << std::endl;
            }

        } else {
            std::cout << "unknows command" << std::endl;
            continue;
        }
    }
}
