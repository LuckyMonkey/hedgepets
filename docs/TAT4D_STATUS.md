# t@4D runbook gap map

Baseline: e7088c7. References below describe the PR baseline, not a claim of acceptance. “Missing” means no implementation was found in the addon inventory; runtime and visual claims not exercised are marked not checked.

## 0.1 Non-negotiables
| Existing | Partial | Missing / not checked |
|---|---|---|
| Local graph and rigid joins (`addons/tat4d/core/t4d_graph.gd:39`, `addons/tat4d/core/t4d_frame.gd:24`); local fixture (`tools/checks/tat4d_check.gd:93`). | Slot separation and node readiness (`addons/tat4d/runtime/t4d_world.gd:16`, `:33`); reusable boundary not yet audited. | Collision readiness, budgets, remote delivery, trace/debugger, playable tasting and visual behavior not checked. |

## 2.2 Source tree
| Existing | Partial | Missing / not checked |
|---|---|---|
| Frame, socket, shape, graph, world and portal view (`addons/tat4d/core/t4d_frame.gd:1`, `t4d_socket.gd:1`, `t4d_shape.gd:1`, `t4d_graph.gd:1`, `addons/tat4d/runtime/t4d_world.gd:1`, `addons/tat4d/render/t4d_portal_view.gd:1`). | Equivalent components differ in names and scope from proposed tree. | Address, transaction, providers, schemas, editor plugin and standalone example absent in baseline; full proposed tree not present. |

## 2.3 Public API
| Existing | Partial | Missing / not checked |
|---|---|---|
| `open`, `prepare`, `travel`, `entered`, `refused` (`addons/tat4d/runtime/t4d_world.gd:11`, `:42`, `:51`, `:123`). | String IDs and dictionary crossing result; graph query (`addons/tat4d/core/t4d_graph.gd:61`). | Specified configure, traveler registration, address, leases, checkpoints, revisions and typed results are absent. |

## 3 Spatial representation
| Existing | Partial | Missing / not checked |
|---|---|---|
| Lattice, shape validation, face sockets and directed graph (`addons/tat4d/core/t4d_shape.gd:33`, `addons/tat4d/core/t4d_socket.gd:14`, `addons/tat4d/core/t4d_graph.gd:39`). | Local frame plus ephemeral slot (`addons/tat4d/runtime/t4d_world.gd:73`); rails represented only by socket geometry. | Typed world/instance/local-pose address, revisions, complete rail and edge metadata absent. |

## 4 Traversal math
| Existing | Partial | Missing / not checked |
|---|---|---|
| Rigid half-turn mapping (`addons/tat4d/core/t4d_frame.gd:24`); swept plane test (`addons/tat4d/runtime/t4d_world.gd:123`); randomized and floor/ceiling math (`tools/checks/tat4d_check.gd:29`). | Host applies returned map; readiness is node existence (`addons/tat4d/runtime/t4d_world.gd:33`). | Transaction identity, collision verification, recovery checkpoint, obstruction and gravity adapter absent; physical seam not checked. |

## 5 Portals
| Existing | Partial | Missing / not checked |
|---|---|---|
| Mapped camera, viewport and shader (`addons/tat4d/render/t4d_portal_view.gd:21`, `:64`). | Layer avoids self-render; caller manages pool (`:8`, `:87`). | Cubemap bake/cache, generalized clipping, recursive budgeting and visual quality not checked. |

## 6 Streaming
| Existing | Partial | Missing / not checked |
|---|---|---|
| Neighbor build and eviction (`addons/tat4d/runtime/t4d_world.gd:51`, `:86`). | One builder at a time; keeps current, previous and neighbors. | State machine, leases, cancellation, budgets, phased activation and failure recovery absent. |

## 7 Content distribution
| Existing | Partial | Missing / not checked |
|---|---|---|
| Builder callback accepts a local habitat (`addons/tat4d/runtime/t4d_world.gd:64`). | Provider boundary implicit in callback. | Catalog, HTTP, validation, cache, publishing, offline and rollback implementations absent. |

## 8 Triggers
| Existing | Partial | Missing / not checked |
|---|---|---|
| Socket crossing detector (`addons/tat4d/runtime/t4d_world.gd:123`). | Portal camera accepts an environment (`addons/tat4d/render/t4d_portal_view.gd:64`). | General environment, audio, weather and interaction triggers absent. |

## 9 Persistence
| Existing | Partial | Missing / not checked |
|---|---|---|
| Runtime active ID and previous edge (`addons/tat4d/runtime/t4d_world.gd:22`). | In-memory only. | State store, stable anchors, checkpoint recovery, migration and simulation tiers absent. |

## 10 Authoring
| Existing | Partial | Missing / not checked |
|---|---|---|
| Programmatic shape/socket validation (`addons/tat4d/core/t4d_shape.gd:33`). | No editor integration in addon inventory. | Dock, gizmos, authoring validation pipeline, CLI and schemas absent. |

## 12 Budgets and metrics
| Existing | Partial | Missing / not checked |
|---|---|---|
| Crossing counter (`addons/tat4d/runtime/t4d_world.gd:24`), portal rest (`addons/tat4d/render/t4d_portal_view.gd:87`). | Neighbor policy bounds simple graphs only; no explicit cap. | Budgets, telemetry, overlay and hardware measurements absent; performance not checked. |

## 14 Phases A–G
| Existing | Partial | Missing / not checked |
|---|---|---|
| A math/graph basics; B live view (`addons/tat4d/core/t4d_frame.gd:24`, `addons/tat4d/render/t4d_portal_view.gd:64`); C polycells (`addons/tat4d/core/t4d_shape.gd:33`). | A local crossing and C neighbor residency (`addons/tat4d/runtime/t4d_world.gd:51`, `:123`). | A playable gate and screenshots not checked; B cubemaps, C leases, D remote content, E vertical slice, F release and G expansions not established by addon. |

## 15 Acceptance matrix
| Existing | Partial | Missing / not checked |
|---|---|---|
| M01–M05 and parts G01–G04 exercised in `tools/checks/tat4d_check.gd:29`, `:57`, `:68`; 100 crossings `:111`. | T02/T03 and S03 exercise math/node presence only; H02 headless intended. | Remaining matrix cases, real physics, resources, networking, persistence, rendering and tasting not checked. |

## 17.2 Review questions
| Existing | Partial | Missing / not checked |
|---|---|---|
| Slot placement and local socket frames (`addons/tat4d/runtime/t4d_world.gd:73`, `:99`); crossing independent of portal (`:123`). | Collision isolation and reusable blank-project integration not checked; active ID inspectable (`:22`). | Collision readiness, slow load/reversal/save, lease/transaction inspection and hands-on seam tasting not established. |

## Next slices

1. Prove and repair atomic two-way graph joins.
2. Build an independent two-room physics fixture and measure the existing crossing gate.
3. Add an explicit collision-ready transaction and typed local address while preserving callers.
4. Taste the seam and capture visual evidence, then scope Phase B.
