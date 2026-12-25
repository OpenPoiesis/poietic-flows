//
//  ComputationOrder.swift
//  poietic-flows
//
//  Created by Stefan Urbanek on 05/11/2025.
//

import Testing
@testable import PoieticFlows
@testable import PoieticCore

@Suite struct SimulationOrderDependencySystemTests {
    let design: Design
    let transaction: Transaction
    let draft: CompositeDraft
    
    init() throws {
        self.design = Design(metamodel: StockFlowDomain.StockFlowMetamodel)
        self.transaction = design.beginTransaction()
        self.draft = transaction.createComposite()
    }
    
    func accept(_ frame: CompositeDraft) throws -> World {
        try design.commit(transaction)
        let composite = try #require(design.compositeVersion(draft.id))
        let world = World(design: design, version: composite)
        return world
    }

    @Test
    func empty() throws {
        let world = try accept(draft)
        try ComputationOrderSystem.update(world)
        let component: SimulationOrder = try #require(world.singleton())
        #expect(component.objects.isEmpty)
    }
    
    @Test func basicOrder() throws {
        // a -> b -> c
        let c = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "c", attributes: ["formula": "b"])
        let b = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "b", attributes: ["formula": "a"])
        let a = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "a", attributes: ["formula": "0"])
        
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: a.objectID, target: b.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: b.objectID, target: c.objectID)
        
        let world = try accept(draft)
        try ComputationOrderSystem.update(world)
        let component: SimulationOrder = try #require(world.singleton())

        #expect(component.objects.count == 3)
        #expect(component.objects[0].objectID == a.objectID)
        #expect(component.objects[1].objectID == b.objectID)
        #expect(component.objects[2].objectID == c.objectID)
    }
    @Test func cycle() throws {
        // a <-> b
        let a = draft.createNode(StockFlowDomain.Types.Auxiliary, name:"a", attributes: ["formula": "b"])
        let b = draft.createNode(StockFlowDomain.Types.Auxiliary, name:"b", attributes: ["formula": "a"])
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: a.objectID, target: b.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: b.objectID, target: a.objectID)

        let world = try accept(draft)
        try ComputationOrderSystem.update(world)
        let component: SimulationOrder? = world.singleton()
        #expect(component == nil)
        
        let aEnt = try #require(world.entity(a.objectID))
        #expect(aEnt.hasIssue(identifier: IssueIdentifier.computationCycle))
        let bEnt = try #require(world.entity(b.objectID))
        #expect(bEnt.hasIssue(identifier: IssueIdentifier.computationCycle))
    }
    @Test func orderWithSpecialAuxiliary() throws {
        // p:Aux -> g:GF -> a:Aux
        let param = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "param", attributes: ["formula": "1"])
        let gf = draft.createNode(StockFlowDomain.Types.GraphicalFunction, name: "gf")
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name:"aux", attributes: ["formula": "gf"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: param.objectID, target: gf.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: gf.objectID, target: aux.objectID)

        let world = try accept(draft)
        try ComputationOrderSystem.update(world)

        let component: SimulationOrder = try #require(world.singleton())
        #expect(component.objects.count == 3)
        #expect(component.objects[0].objectID == param.objectID)
        #expect(component.objects[1].objectID == gf.objectID)
        #expect(component.objects[2].objectID == aux.objectID)

    }
    @Test func independentObjectsFollowCompositeOrder() throws {
        let high = draft.create(StockFlowDomain.Types.Auxiliary,
                                objectID: ObjectID(intValue: 30),
                                topology: .node,
                                attributes: ["name": "high", "formula": "0"])
        let low = draft.create(StockFlowDomain.Types.Auxiliary,
                               objectID: ObjectID(intValue: 10),
                               topology: .node,
                               attributes: ["name": "low", "formula": "0"])
        let middle = draft.create(StockFlowDomain.Types.Auxiliary,
                                  objectID: ObjectID(intValue: 20),
                                  topology: .node,
                                  attributes: ["name": "middle", "formula": "0"])

        let world = try accept(draft)
        try ComputationOrderSystem.update(world)

        let component: SimulationOrder = try #require(world.singleton())
        let ids = component.objects.map { $0.objectID }
        #expect(ids == [high.objectID, low.objectID, middle.objectID])
    }
}
