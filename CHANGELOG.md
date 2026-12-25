# Changelog

What changed in each release of `HaoZeke/asv_bench_mpi`.

- - -
## [v0.2.0](https://github.com/HaoZeke/asv_bench_mpi/releases/tag/v0.2.0) - 2026-12-08
First tagged version.

#### Features
- Measure MPI programs with `mpi_time_*` and `mpi_track_*` benchmarks.
- Launch compiled C and Fortran functions with `native_time_*` and `native_track_*` benchmarks, from a compiled module that releases the global interpreter lock.
- Load the profiler mpiP into a run, and track the values of its report with `mpip_track_*` benchmarks.

#### Documentation
- Add the manual.
