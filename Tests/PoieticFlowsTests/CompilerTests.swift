//
//  CompilerTests.swift
//
//
//  Created by Stefan Urbanek on 09/06/2023.
//

import Testing
@testable import PoieticFlows
@testable import PoieticCore

extension CompositeDraft {
    @discardableResult
    public func createEdge(_ type: ObjectType,
                           origin: ObjectDraft,
                           target: ObjectDraft,
                           attributes: [String:Variant] = [:]) -> ObjectDraft {
        precondition(type.topologyType == .edge, "Structural type mismatch")
        precondition(contains(origin.objectID), "Missing edge origin")
        precondition(contains(target.objectID), "Missing edge target")

        let draft = create(type, topology: .edge(origin.objectID, target.objectID), attributes: attributes)
        
        return draft
    }

}

@Suite struct CompilerTest {
    let design: Design
    let transaction: Transaction
    let draft: CompositeDraft
    let world: World
    
    init() throws {
        self.design = Design(metamodel: StockFlowDomain.StockFlowMetamodel)
        self.transaction = design.beginTransaction()
        self.draft = transaction.createComposite()
        self.world = World(design: design)
        self.world.addSchedule(Schedule(
            label: PlaneChangeSchedule.self,
            systems: SimulationPlanningSystems
        ))
    }
   
    func acceptAndUpdate() throws {
        try design.commit(transaction)
        let composite = try #require(design.compositeVersion(draft.id))
        world.setVersion(composite)
        try world.run(schedule: PlaneChangeSchedule.self)
    }
    
    @Test func noComputedVariables() throws {
        try acceptAndUpdate()
        let plan: SimulationPlan = try #require(world.singleton())
        
        #expect(plan.simulationObjects.count == 0)
        #expect(plan.stateVariables.count == BuiltinVariable.allCases.count)
    }
    
    @Test func computedVariables() throws {
        draft.createNode(StockFlowDomain.Types.Stock, name: "a", attributes: ["formula": "0"])
        draft.createNode(StockFlowDomain.Types.Stock, name: "b", attributes: ["formula": "0"])
        draft.createNode(StockFlowDomain.Types.Stock, name: "c", attributes: ["formula": "0"])
        draft.createNode(StockFlowDomain.Types.Note, name: "note")
        
        try acceptAndUpdate()
        let plan: SimulationPlan = try #require(world.singleton())
        let names = plan.simulationObjects.map { $0.nameKey } .sorted()
        
        #expect(names == ["a", "b", "c"])
        #expect(plan.stateVariables.count == 3 + BuiltinVariable.allCases.count)
    }
    
    @Test func duplicateName() throws {
        // Testing whether the planner picks-up the InvalidName tag (regression after name normalisation)
        draft.createNode(StockFlowDomain.Types.Auxiliary, name: "x", attributes: ["formula": "10"])
        draft.createNode(StockFlowDomain.Types.Auxiliary, name: "x", attributes: ["formula": "20"])
        
        try acceptAndUpdate()
        let plan: SimulationPlan? = world.singleton()
        #expect(plan == nil)
    }

    @Test func reservedName() throws {
        // Testing whether the planner picks-up the InvalidName tag (regression after name normalisation)
        draft.createNode(StockFlowDomain.Types.Auxiliary, name: "time", attributes: ["formula": "10"])
        
        try acceptAndUpdate()
        let plan: SimulationPlan? = world.singleton()
        #expect(plan == nil)
    }

    @Test func badFunctionName() throws {
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "a", attributes: ["formula": "nonexistent(10)"])
        
        try acceptAndUpdate()
        let plan: SimulationPlan? = world.singleton()
        #expect(plan == nil)

        let entity = try #require(world.entity(aux.objectID))
        #expect(entity.hasIssue(identifier: "expression.unknown_function",
                                details: ["function": "nonexistent"]))
    }

    @Test func singleComputedVariable() throws {
        let _ = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "a", attributes: ["formula": "if(time < 2, 0, 1)"])
        
        try acceptAndUpdate()
        let plan: SimulationPlan = try #require(world.singleton())
        let names = plan.simulationObjects.map { $0.nameKey }.sorted()
        
        #expect(names == ["a"])
    }

    @Test func inflowOutflow() throws {
        let a = draft.createNode(StockFlowDomain.Types.Stock, name: "a", attributes: ["formula": "0"])
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate, name: "f", attributes: ["formula": "1"])
        let b = draft.createNode(StockFlowDomain.Types.Stock, name: "b", attributes: ["formula": "0"])

        draft.createEdge(StockFlowDomain.Types.Flow, origin: a, target: flow)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flow, target: b)
        
        try acceptAndUpdate()
        let plan: SimulationPlan = try #require(world.singleton())

        let aIndex = try #require(plan.stocks.firstIndex { $0.objectID == a.objectID })
        let bIndex = try #require(plan.stocks.firstIndex { $0.objectID == b.objectID })

        #expect(plan.stocks.count == 2)
        #expect(plan.stocks[aIndex].objectID == a.objectID)
        #expect(plan.stocks[aIndex].inflows == [])
        
        let index = try #require(plan.flows.firstIndex { $0.objectID == flow.objectID })
        #expect(plan.stocks[aIndex].outflows == [index])

        #expect(plan.stocks[bIndex].objectID == b.objectID)
        #expect(plan.stocks[bIndex].inflows == [index])
        #expect(plan.stocks[bIndex].outflows == [])
    }
    
    @Test func disconnectedGraphicalFunction() throws {
        let gf = draft.createNode(StockFlowDomain.Types.GraphicalFunction,
                                  name: "g")

        try acceptAndUpdate()
        let plan: SimulationPlan? = world.singleton()
        #expect(plan == nil)
        let entity = try #require(world.entity(gf.objectID))
        #expect(entity.hasIssue(identifier: "missing_required_parameter"))
    }

    @Test func graphicalFunctionComputation() throws {
        let points = [Point(x:0, y:0), Point(x: 10, y:10)]
        let p = draft.createNode(StockFlowDomain.Types.Auxiliary, name:"p", attributes: ["formula": "0"])
        let gf = draft.createNode(StockFlowDomain.Types.GraphicalFunction,
                                  name: "g",
                                  attributes: ["graphical_function_points": Variant(points)])
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name:"a", attributes: ["formula": "g"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: p, target: gf)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: gf, target: aux)

        try acceptAndUpdate()
        let plan: SimulationPlan = try #require(world.singleton())
        let object = try #require(plan.simulationObject(gf.objectID),
                                  "No compiled variable for the graphical function")

        switch object.computation {
        case .graphicalFunction(let fn):
            #expect(fn.function.points == points)
        default:
            Issue.record("Graphical function compiled as: \(object.computation)")
        }
    }
}
