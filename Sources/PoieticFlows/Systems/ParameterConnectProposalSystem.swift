//
//  AutoParameterProposalSystem.swift
//  poietic-flows
//
//  Created by Stefan Urbanek on 09/11/2025.
//

import PoieticCore

/// Component that proposes parameter edges to be created or removed.
///
/// The component is created by the ``ParameterConnectionProposalSystem`` and is typically
/// set as a singleton component.
///
public struct ParameterProposal: Component {
    public struct EdgeProposal {
        public let origin: ObjectID
        public let target: ObjectID
    }
    /// IDs of unused parameter edges.
    public let toRemove: [ObjectID]
    /// Endpoints of edges to be created. Create edges of type `Parameter`.
    public let toAdd: [EdgeProposal]
    
    /// IDs of single-input auxiliaries (GraphicalFunction, Delay, Smooth) missing their required
    /// unnamed input parameter,
    public let missingUnnamed: [ObjectID]
    
    /// Flag whether there are any parameters to be removed or added.
    ///
    public var isEmpty: Bool { toRemove.isEmpty && toAdd.isEmpty }
}

/// System that proposes parameter edges to be added and to be removed. The proposal is based on
/// the parameter names used in parsed expressions (typically from `formula` attribute) and
///
/// - **Input:** Singleton ``SimulationNameLookup``
///   and objects with ``ResolvedParameters``.
///
///   If a singleton `Selection` is present and is not empty, then only objects in the selection
///   are considered.
///
/// - **Output:** ``ParameterProposal`` singleton.
/// - **Forgiveness:** Nothing is proposed if the singleton is missing.
/// - **Issues:** No issues created.
///
/// After updating the world using the system, one can remove and create parameter edges
/// as follows:
///
/// ```swift
/// // Assume the world and trans are given as:
/// let world: World
/// let trans: TransientPlane
///
/// let proposal: ParameterProposal = world.singleton()!
///
/// for id in proposal.toRemove {
///     trans.removeCascading(id)
/// }
/// for edgeProposal in proposal.toAdd {
///     trans.createEdge(.Parameter,
///                      origin: edgeProposal.origin,
///                      target: edgeProposal.target)
/// }
/// ```

public struct ParameterConnectionProposalSystem: System {
    public static let dependencies: [SystemDependency] = [
        .after(NameValidationSystem.self),
        .after(ParameterResolutionSystem.self), // We need variable names
    ]

    public static func update(_ world: World) throws (InternalSystemError) {
        guard let lookup: SimulationNameLookup = world.singleton()
        else { return }
        
        let contained: Set<ObjectID>
        if let selection: Selection = world.singleton(),
           let composite = world.version
        {
            contained = Set(composite.contained(selection))
        }
        else {
            contained = Set()
        }
        
        var toRemove: [ObjectID] = []
        var toAdd: [ParameterProposal.EdgeProposal] = []
        var missingUnnamed: [ObjectID] = []

        for (entity, resolution) in world.query(ResolvedParameters.self) {
            guard let objectID = entity.objectID
            else { continue }

            guard contained.isEmpty || contained.contains(objectID) else {
                continue
            }
            
            toRemove += resolution.unused
            
            for name in resolution.missing {
                guard let parameterID = lookup.namedObjects[name]
                else { continue }
                
                let edge = ParameterProposal.EdgeProposal(origin: parameterID, target: objectID)
                toAdd.append(edge)
            }
            
            if resolution.missingUnnamed > 0 {
                missingUnnamed.append(objectID)
            }
        }
        let proposal = ParameterProposal(toRemove: toRemove, toAdd: toAdd, missingUnnamed: missingUnnamed)
        world.setSingleton(proposal)
    }
}
