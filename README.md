# AccelFuse

AccelFuse is the combined-accelerator FPGA prototype from Case Study 1 of
our HPCA 2027 paper, *AccelGuide: Profiling to Guide Acceleration at Scale*.
It runs RPC processing, (de)serialization, and GZip (de)compression as one
pipeline on the NIC. Requests therefore no longer bounce between separate
accelerators and the CPU.

AccelFuse extends the [Dagger](https://github.com/barabanshek/Dagger) RPC
NIC (ASPLOS '21). Dagger's original documentation is in
[`Dagger_README.md`](Dagger_README.md); this file covers what AccelFuse
changes and how to build it.

## What AccelFuse adds to Dagger

- **`hw/rtl/rpc.sv`:** RPC (de)serialization, with an in-place path that
  feeds requests through the GZip compression engine (enabled by the `COMPRESS` define).
- **`hw/rtl/reassembly_buffer.sv`:** Reassembles RPCs larger than the
  network MTU, which Dagger's RPC engine does not support, in a ~32 KB
  on-chip buffer.
- **`hw/rtl/gzip_header.sv`:** GZip compression framing.
- **GZip engine:** Generated from Intel's oneAPI decompress reference design
  as IP cores in `hw/ip/` (see below).
- **`sw/apps/`:** FPGA ports of Memcached, MICA, and Redis, a key-value-store (KVS) client
  (`kvs_client`), and a gRPC KVS client used for the CPU baseline
  (`kvs_client_grpc`).

## Requirements

- **FPGA:** Intel Programmable Acceleration Card (PAC) with Arria 10 GX 1150.
- **Host:** x86 server with AVX-512 support, with the PAC in a PCIe Gen3 x16
  slot. We used an Intel Xeon Gold 5515+.
- **Tools:**
  - Intel Quartus Prime Pro
  - [OPAE SDK 1.1.0](https://opae.github.io/1.1.0/index.html) and the PAC A10
    platform release (`$OPAE_PLATFORM_ROOT`)
  - [Intel FPGA Basic Building Blocks (BBB) 1.1.0-2](https://github.com/OPAE/intel-fpga-bbb/archive/refs/tags/1.1.0-2.tar.gz)
  - Intel oneAPI 2024.0 (Base Toolkit and the FPGA Support Package), to
    generate the GZip engine IP from the
    [decompress reference design](https://github.com/oneapi-src/oneAPI-samples/tree/release/2024.0/DirectProgramming/C%2B%2BSYCL_FPGA/ReferenceDesigns/decompress)
- **Software:** Linux v5.0 or greater, GCC with C++14,
  CMake, Python 3, and development packages for `libhugetlbfs`, `libevent`,
  Boost (`iostreams`), and `zlib`.

## 1. Generate the GZip engine IP

AccelFuse's GZip engine builds from Intel's oneAPI.

```bash
source /opt/intel/oneapi/setvars.sh

git clone --depth 1 --branch release/2024.0 \
  https://github.com/oneapi-src/oneAPI-samples.git
cd oneAPI-samples/DirectProgramming/C++SYCL_FPGA/ReferenceDesigns/decompress/src

icpx -fsycl -fintelfpga -qactypes -fconstexpr-steps=5084968 \
  -DGZIP -DFPGA_HARDWARE -I../../../include \
  -Xshardware -Xstarget=Arria10 -Xsseed=1 \
  -fsycl-link=early -fsycl-device-code-split=per_kernel \
  main.cpp -o ip_out
```

This produces six directories, `ip_out.prj` through `ip_out.prj_5`, one per
kernel.

### Check which directory holds which kernel

The directory numbering must match what `hw/rtl/rpc.sv` instantiates. List
each directory's pipes:

```bash
for d in ip_out.prj*; do
  echo "$d: $(grep -ho 'acl_c_[A-Za-z0-9]*_pipe_channel_\(read\|write\)' \
    $d/*_di_inst.v | sort -u | tr '\n' ' ')"
done
```

`rpc.sv` expects this mapping:

| Directory | Kernel | Pipes |
|---|---|---|
| `ip_out.prj_1` | Huffman decoder | `GzipMetadataToHuffmanPipeID` → `HuffmanToLZ77PipeID` |
| `ip_out.prj_2` | LZ77 decoder | `HuffmanToLZ77PipeID` → `LZ77ToByteStackerPipeID` |
| `ip_out.prj_3` | Byte stacker | `LZ77ToByteStackerPipeID` → `OutPipeId` |

The other three kernels are unused. If your numbering differs, update the
module names (`ip_out_1_di`, etc.) in `rpc.sv` to match.

### Copy the IP into AccelFuse

```bash
cp -r ip_out.prj ip_out.prj_* /path/to/AccelFuse/hw/ip/
ls /path/to/AccelFuse/hw/ip/ip_out.prj*/kernel_system.qip   # six files
```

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

Synthesis may take several hours. Before programming the FPGA, check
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

Run clients and servers on separate physical cores, using `taskset`. 

## License and attribution

AccelFuse is released under the MIT License (see [`LICENSE`](LICENSE)).
It builds on:

- [Dagger](https://github.com/barabanshek/Dagger), by Nikita Lazarev et
  al. (ASPLOS '21), under the MIT License (Copyright (c) 2021 Nikita Lazarev).
- Intel's oneAPI decompress reference design (MIT License, Copyright Intel
  Corporation), from which the GZip engine IP is generated.
- Memcached (BSD-3-Clause), MICA (Apache-2.0), and Redis 7.4.1
  (RSALv2/SSPLv1), which keep their original licenses.

## Citation

```latex
@inproceedings{rancic:hpca27:accelguide,
title={{AccelGuide: Profiling to Guide Acceleration at Scale}},
author={Rancic, Mihailo and Imran, Talha and Kolli, Aasheesh and Chang, Jichuan and Ranganathan, Parthasarathy and Sriraman, Akshitha},
booktitle={International Symposium on High-Performance Computer Architecture},
year={2027}}
```
