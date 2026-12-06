# AccelFuse

AccelFuse is the combined-accelerator FPGA prototype from Case Study 1 of
our HPCA 2027 paper, *Scout: Profiling to Guide Acceleration at Scale*.
It runs RPC processing, (de)serialization, and GZip (de)compression as one
pipeline on the NIC. Requests therefore no longer bounce between separate
accelerators and the CPU.

AccelFuse extends the [Dagger](https://github.com/barabanshek/Dagger) RPC
NIC (ASPLOS '21). Dagger's original documentation is in
[`Dagger_README.md`](Dagger_README.md); this file covers what AccelFuse
changes and how to build it.

> **Artifact evaluation:** this repository is submitted for the *Available*
> badge only. Building and running it requires the FPGA testbed below. The
> profiling results in the paper are reproduced by the separate AccelGuide
> artifact (**[TODO: AccelGuide URL]**), which needs no special hardware.

## What AccelFuse adds to Dagger

- **`hw/rtl/rpc.sv`:** RPC (de)serialization, with an in-place path that
  feeds requests through the GZip engine (enabled by the `COMPRESS` define).
- **`hw/rtl/reassembly_buffer.sv`:** reassembles RPCs larger than the
  network MTU, which Dagger's RPC engine does not support, in a ~32 KB
  on-chip buffer.
- **`hw/rtl/gzip_header.sv`:** GZip framing.
- **GZip engine:** generated from Intel's oneAPI GZip reference design as IP
  cores (`hw/ip/`, see below).
- **`hw/rtl/build_configs/loopback_mmio_pac_a10_decompress.txt`:** the build
  configuration for the prototype in the paper.
- **`sw/apps/`:** FPGA ports of Memcached, MICA, and Redis, a KVS client
  (`kvs_client`), and a gRPC KVS client used for the CPU baseline
  (`kvs_client_grpc`).

## Repository layout

```
hw/
  rtl/                 SystemVerilog sources (NIC, RPC, GZip integration)
    build_configs/     Quartus build configurations
  ip/                  generated GZip engine IP (you create this; see below)
sw/
  src/                 host runtime (libdagger)
  codegen/             RPC stub generator
  apps/                Memcached, MICA, Redis ports and KVS clients
```

## Requirements

- **FPGA:** Intel Programmable Acceleration Card (PAC) with Arria 10 GX 1150.
- **Host:** x86 server with AVX-512 support (the software is compiled
  with `-mavx512f`), with the PAC in a PCIe Gen3 x16 slot. We used an Intel
  Xeon Gold 5515+.
- **Tools:**
  - Intel Quartus Prime Pro **[TODO: version]**
  - OPAE SDK **[TODO: version]** and the PAC A10 platform release
    (`$OPAE_PLATFORM_ROOT`)
  - Intel FPGA Basic Building Blocks (BBB) 1.1.0-2
  - Intel oneAPI **[TODO: version]** with FPGA support, to generate the GZip
    engine IP
- **Software:** Linux **[TODO: distribution and version]**, GCC with C++14,
  CMake, Python 3, and development packages for `libhugetlbfs`, `libevent`,
  Boost (`iostreams`), and `zlib`.

## 1. Generate the GZip engine IP

The GZip engine is built from Intel's oneAPI GZip reference design and
exported as Quartus IP. The build configuration expects these files:

```
hw/ip/ip_out.prj/kernel_system.qip
hw/ip/ip_out.prj_1/kernel_system.qip
hw/ip/ip_out.prj_2/kernel_system.qip
hw/ip/ip_out.prj_3/kernel_system.qip
hw/ip/ip_out.prj_4/kernel_system.qip
hw/ip/ip_out.prj_5/kernel_system.qip
```

**[TODO: oneAPI sample and commit used, any modifications, and the
commands that generate each `ip_out.prj*` directory, or a link to the
pre-generated IP.]**

## 2. Build the hardware

```bash
# Intel FPGA Basic Building Blocks, referenced by the build configuration
wget https://github.com/OPAE/intel-fpga-bbb/archive/refs/tags/1.1.0-2.tar.gz
tar -xf 1.1.0-2.tar.gz
export FPGA_BBB_CCI_SRC=$PWD/intel-fpga-bbb-1.1.0-2

cd hw
afu_synth_setup --source rtl/build_configs/loopback_mmio_pac_a10_decompress.txt build
cd build
$OPAE_PLATFORM_ROOT/bin/run.sh
```

Synthesis takes **[TODO: duration]**. Before programming the FPGA, check
the timing report in `hw/build/` to confirm that the design meets timing.

## 3. Program the FPGA

```bash
fpgaconf hw/build/*.gbs
```

## 4. Build the software

```bash
cd sw
mkdir build && cd build
cmake ..
make -j
```

This builds the host runtime and all applications for the PAC A10
platform. Relative to `sw/build/`, the main binaries are:

- KVS client: `apps/kvs_client/dagger_kvs_client`
- MICA: `apps/mica/dagger_mica_server`
- Memcached: `../apps/memcached/memcached/memcached` (built in the source tree)
- Redis: `../apps/redis/redis-stable/src/redis-server` (built in the source tree)

If the Redis build fails with `./configure: not found`, run `autoconf` in
`sw/apps/redis/redis-stable/deps/jemalloc` and rebuild.

## 5. Run a key-value store

The commands in this section run from `sw/build/`. Generate a dataset (100K pairs, 16 B keys, 32 B values):

```bash
python3 ../apps/kvs_client/gen_dataset.py kvs_dataset.data 100000 16 32 _ +
```

Start a server, for example Memcached:

```bash
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:$PWD/apps/memcached
../apps/memcached/memcached/memcached --threads=1 --memory-limit=2048
```

MICA needs 2 MB hugepages mounted with `hugetlbfs`. It reserves 4 GB per
thread, and reads the mount point from `MICA_SHM_DIR` (default `/mnt/huge`):

```bash
./apps/mica/dagger_mica_server --threads 1
```

In another terminal, start the client with the number of provisioned
threads, then issue commands:

```bash
./apps/kvs_client/dagger_kvs_client 1
set 0 key value
get 0 key
benchmark 1 10000 kvs_dataset.data results.dst 20 1000
```

`benchmark` takes: threads, requests, dataset, output file, set/get
fraction, and delay between requests.

Run clients and servers on separate physical cores, using `taskset`. On
multi-socket hosts, use the NUMA node the FPGA is attached to; otherwise
performance drops sharply.

## Reproducing the paper's FPGA results (Fig. 13)

**[TODO: exact server/client commands, thread counts, request rates,
and how latency and throughput were measured for Fig. 13; the CPU
baseline setup (gRPC services); and any scripts used to plot the results.]**

## Simulation

**[TODO: `loopback_mmio_pac_a10_decompress_sim.txt` targets Intel's ASE
simulator but is out of date with the current design. Either update it or
remove this section.]** For simulating the base Dagger design, see
[`Dagger_README.md`](Dagger_README.md#running-in-simulation).

## License and attribution

AccelFuse is released under the MIT License (see [`LICENSE`](LICENSE)).
It builds on:

- [Dagger](https://github.com/barabanshek/Dagger), by Nikita Lazarev et
  al. (ASPLOS '21). **[TODO: Dagger's license and copyright notice.]**
- Intel's oneAPI GZip reference design. **[TODO: license and notice.]**
- Memcached (BSD-3-Clause), MICA (Apache-2.0), and Redis 7.4.1
  (RSALv2/SSPLv1), which keep their original licenses.

## Citation

**[TODO: BibTeX for the HPCA 2027 paper.]**
