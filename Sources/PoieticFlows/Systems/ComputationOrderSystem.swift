//
//  ComputationalObjectsSystem.swift
//  poietic-flows
//
//  Created by Stefan Urbanek on 30/10/2025.
//

import PoieticCore

/// System that collects objects for computation and orders them by computational dependency.
///
/// The computational dependency is determined by edges of type `Parameter`.
///
/// - **Input:** Simulation objects (is `Stock` || is `FlowRate` || has trait `Auxiliary`)
/// - **Output:**
///     - Ordered list of objects in ``SimulationOrder``.
///     - Role associated with each object in ``SimulationRole``.
/// - **Forgiveness:** Nothing to be forgiven.
/// - **Issues Appended:**
///     - `computation_cycle`: Node is part of a computation cycle.
///
public struct ComputationOrderSystem: System {
    public static let IssueSourceName = "ComputationOrderSystem"
    
    public static func update(_ world: World) throws (InternalSystemError) {
        guard let composite = world.version
        else { return }
        
        guard let ordered = orderedObjects(world: world, composite: composite) else {
            return
        }

        var stocks: [ObjectID] = []
        var flows: [ObjectID] = []
        
        for (object, role) in ordered {
            guard let entity = world.entity(object.objectID) else { continue  /* Error? */ }

            switch role {
            case .stock: stocks.append(object.objectID)
            case .flow: flows.append(object.objectID)
            case .auxiliary: break
                
            }
            entity.setComponent(role)
        }
        
        let objects = ordered.map { $0.object }
        let orderComponent = SimulationOrder( objects: objects )
        
        world.setSingleton(orderComponent)
    }
    
    /// Return simulation objects with their simulation roles.
    ///
    /// The order of the returned objects is the order of the composite's objects.
    ///
    static func filterSimulationObjects(composite: CompositeVersion) -> [(object: ObjectVersion, role: SimulationRole)] {
        var result: [(object: ObjectVersion, role: SimulationRole)] = []
        for object in composite.objects {
            let role: SimulationRole

            // TODO: Should we use Trait.Stock?
            if object.type.matches(StockFlowDomain.Types.Stock) {
                role = .stock
            }
            else if object.type.matches(StockFlowDomain.Types.FlowRate) {
                role = .flow
            }
            else if object.type.hasTrait(StockFlowDomain.Traits.Auxiliary) {
                role = .auxiliary
            }
            else { // Not a simulation object
                continue
            }
            result.append((object: object, role: role))
        }
        return result
    }
    
    /// Return simulation objects in computational dependency order.
    ///
    /// When several objects are available at the same time, the object that
    /// appears earliest in the composite's object order is chosen.
    ///
    static func orderedObjects(world: World, composite: CompositeVersion) -> [(object: ObjectVersion, role: SimulationRole)]? {
        // TODO: Replace with SimulationObject trait once we have it (there are practical reasons we don't yet)
        // TODO: Should we use Trait.Stock?
        let simulationObjects = filterSimulationObjects(composite: composite)
        /// NOTE: Object IDs and version IDs within a composite are guaranteed to be unique;
        ///       this is safe dictionary construction.
        let roles = Dictionary(uniqueKeysWithValues: simulationObjects.map {
            ($0.object.objectID, $0.role)
        })

        let parameterEdges: [DesignObjectEdge] = composite.edges.filter {
            $0.object.type.matches(StockFlowDomain.Types.Parameter)
        }

        let nodeIDs = simulationObjects.map { $0.object.objectID }
        let parameterDependency = Graph(nodes: nodeIDs, edges: parameterEdges)
        
        guard let ordered: [ObjectID] = parameterDependency.topologicalSort() else {
            let cycleEdges = parameterDependency.cycles()
            var nodes: Set<ObjectID> = Set()
            
            for edge in cycleEdges {
                guard let entity = world.entity(edge.id) else { continue }
                nodes.insert(edge.origin)
                nodes.insert(edge.target)
                let issue = Issue(
                    identifier: IssueIdentifier.computationCycle,
                    severity: .error,
                    source: Self.IssueSourceName,
                    message: "Edge is part of a computation cycle",
                )
                entity.appendIssue(issue)
            }
            for node in nodes {
                guard let entity = world.entity(node) else { continue }
                let issue = Issue(
                    identifier: IssueIdentifier.computationCycle,
                    severity: .error,
                    source: Self.IssueSourceName,
                    message: "Node is part of a computation cycle",
                    hints: [
                        "Disconnect at least one of the parameter connections that is causing the cycle"
                    ]
                )
                entity.appendIssue(issue)
            }
            return nil
        }

        let result: [(object: ObjectVersion, role: SimulationRole)] = ordered.compactMap {
            guard let object = composite[$0],
                  let role = roles[$0]
            else { return nil }
            return (object: object, role: role)
        }
        return result
    }
}

