# LCommon

Foundation-free Swift utilities for geometry, meshes, grids, numerics and concurrency. It builds
on Linux as well as Apple platforms, and needs no packages beyond its sister **CommonCore**.

LCommon re-exports CommonCore, so `import LCommon` also brings in CommonCore's maths, vectors,
transforms (`Mat3`, `Mat4`, `Quat`), colors, JSON, random numbers and animation. See
[CommonCore's README](../CommonCore/README.md).

## Features

### Geometry primitives
- Axes (`Axis2D`, `Axis3D`) with projection and shuffling helpers.
- Floating-point boxes (`Box2`, `Box3`): expand, pad, overlap and range queries.
- 2D and 3D edges, triangles, planes and half-planes, with intersection and distance tests.
- Index-based references (`Ref.Edge`, `Ref.Triangle`), plus chain-finding over edge sets.
- `Triplet` and the `Triangular` protocol for any three-of-a-kind; `Trinary` for side-of tests
  (positive, negative, on).
- Unit vectors (`Unit2`, `Unit3`), flat projections (`FlatSpace`), convexity testing and merging
  of nearby points.

### Polygons
- Looping access around closed polygons: next/previous elements, edge pairs and corners.
- Winding, Newell normals, point-in-convex tests and splitting a polygon into convex pieces.
- Insetting polygons in 2D and 3D, and finding when an inset collapses a corner or splits
  (the building blocks of a straight skeleton).

### Meshes
- A common interface for read-only meshes (`MeshGeometryProviding`) with position, normal and
  texture buffers. It has stored, triangle and quad mesh types, plus lazy translate, scale,
  rotate, remap and combine wrappers.
- `MutableMesh`: an editable polygon mesh with point/edge/polygon adjacency and per-corner
  attributes (normals and UVs that can differ at a shared point). It can add, move, edit and
  delete polygons and points, split edges and re-divide polygons, and export to a stored mesh.
- Mesh analysis and shading: manifold and orientability checks, geometric normals, flat or
  crease-aware smooth normals, and projected or square UVs.
- `EditOverlayMesh` records edits over a base mesh without changing it. It includes one-step
  Catmull-Clark subdivision.
- `MutableMeshConvert` presents a mesh in other coordinates, for example snapped integer
  positions for robust processing.
- Generators: platonic solids, regular polygons, function surface plots and debug markers.

### Integer geometry and exact arithmetic
- Integer vectors with neighbor queries, integer boxes (`IBox`) and a bounding volume hierarchy
  (`BVH`) for finding overlapping pairs.
- Float ↔ integer coordinate conversion at a chosen precision, with vertex maps that
  merge points that round to neighbors.
- Overflow-free intermediate arithmetic: `Int32`/`Int64` operations that widen to
  `Int64`/`Int128` for dot products, cross products and determinants, and `Ratio128` for exact
  rational comparisons.

### Grids and images
- `Square` grid coordinates; whole and offset grids; fields that attach a value to each cell;
  splitting a grid into chunks.
- `PixelImage`: an RGBA pixel buffer on a grid, with fill, pixel and line drawing.

### Numerics
- `Complex` numbers: `Numeric` arithmetic, polar form and `exp`.
- Optimisation: gradient descent (`ContinuousVectorModel`), genetic selection (`GenePool`) and
  simulated annealing (`AnnealableState`), including a parallel annealer that evaluates
  independent changes concurrently.
- Dense matrices (`Matrix<Float>`, `Matrix<Double>`) of any size: O(1) transpose views, SIMD
  matrix and matrix-vector products, outer products.
- Symbolic expressions (`Symbolic`): simplification and partial derivatives, plus linear models
  (fully connected, valid convolution) that compile to fast evaluators over arrays.
- Neural networks (`NeuralNetwork`): fully connected layers as a weight matrix (`DenseLayer`) or
  from any symbolic linear model (`SymbolicLayer`), with tanh, sigmoid and ReLU activations and
  dropout (`DropoutLayer`).
  Train by minibatch gradient descent on mean squared error, or mutate for evolutionary search.
- Order statistics without sorting: `nthSmallest`, `quantile` and `median` in average O(n).
- `clamped(to:)`, `wrapped(into:)` (like an angle into `0 ..< 360`) and `blend` for scalars and SIMD vectors.
- Running statistics: mean and standard deviation, and exponential moving averages.
- Gregorian calendar helpers: leap years, days per month and year, the weekday of January 1.

### Text output
- Fixed-decimal number formatting and aligned number columns, without Foundation.
- Padding, alignment and side-by-side columns of lines.
- `Histogram`: text bar charts of integer or real samples, with round bin widths chosen
  automatically by `Histogram.distribution(of:)`.
- Tree diagrams of any structure, via `TreeDescribable` or a closure.

### Collections and sequences
- Sequences built from a closure or an index function; `enumerated` over custom sequences.
- `BestOfMany` keeps the best element by a metric; soft-max choice, duplicate
  removal and permutations.
- `PezArray`: an array with stable ids that survive deletions.
- Copy-on-edit overlays (`ArrayOverride`, `DictionaryOverride`, `PezArrayOverride`) that record
  changes over a base collection without copying it.

### Concurrency
- `WorkGang`: an actor that spreads jobs over a pool of `Worker`s and merges their results;
  merging can spawn follow-up jobs. A tiled Mandelbrot renderer is included as an example.
- `AsyncContainer`: a thread-safe value that can be set directly or computed lazily. Waiting
  callers share one computation, and setting a new value cancels a stale one.

## Requirements

- Swift 6.4 tools, Swift 6 language mode.
- CommonCore checked out next to this package (`../CommonCore`); it is referenced by path.

## Building and testing

```bash
swift build
swift test
```

Tests use Swift Testing and live in `Tests/LCommonTests`.
