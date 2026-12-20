//
//  ParameterResolutionSystemTests.swift
//  poietic-flows
//
//  Created by Stefan Urbanek on 05/11/2025.
//

import Testing
@testable import PoieticFlows
@testable import PoieticCore

@Suite struct ParameterResolutionSystemTests {
    let design: Design
    let transaction: Transaction
    let draft: CompositeDraft

    init() throws {
        self.design = Design(metamodel: StockFlowDomain.StockFlowMetamodel)
        self.transaction = design.beginTransaction()
        self.draft = transaction.createComposite()
    }

    func accept(_ draft: CompositeDraft) throws -> World {
        try design.commit(transaction)
        let composite = try #require(design.compositeVersion(draft.id))
        let world = World(design: design, version: composite)
        return world
    }
    
    func update(_ world: World) throws {
        try NameNormalizationSystem.update(world)
        try ExpressionParserSystem.update(world)
        try ParameterResolutionSystem.update(world)
    }
    
    // MARK: - Basic Sanity Tests

    @Test func noComponentForNonFormulaNode() throws {
        // DesignInfo has no formula, so no ResolvedParametersComponent should be created
        let info = draft.create(BasicDomain.Types.DesignInfo, topology: .unstructured)

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(info.objectID))
        let component: ResolvedParameters? = entity.component()
        #expect(component == nil)
    }

    // MARK: - Formula Tests

    @Test func formulaWithoutParameters() throws {
        // Formula "1 + 1" requires no parameters
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary,
                                   name: "aux", attributes: ["formula": "1 + 1"])

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(aux.objectID))
        let component: ResolvedParameters? = entity.component()
        #expect(component == nil, "No component should be created when no parameters needed")
        #expect(!entity.hasIssues)
    }

    @Test func formulaWithCorrectParameter() throws {
        // Formula "x" with parameter x connected
        let x = draft.createNode(StockFlowDomain.Types.Auxiliary,
                                 name: "x",
                                 attributes: ["formula": "10"])
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary,
                                   name: "consumer",
                                   attributes: ["formula": "x"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: x.objectID, target: aux.objectID)

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(aux.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connected.count == 1)
        #expect(component.connected["x"] == x.objectID)
        #expect(component.missing.isEmpty == true)
        #expect(component.unused.isEmpty == true)
        #expect(!entity.hasIssues)
    }
    
    @Test func formulaWithCorrectNormalizedParameter() throws {
        // Formula "x" with parameter x connected
        let pg = draft.createNode(StockFlowDomain.Types.Auxiliary,
                                  name: "population \n growth",
                                  attributes: ["formula": "10"])
        let x = draft.createNode(StockFlowDomain.Types.Auxiliary,
                                 name: "x",
                                 attributes: ["formula": "population_growth"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: pg.objectID, target: x.objectID)

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(x.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connected.count == 1)
        #expect(component.connected["population_growth"] == pg.objectID)
        #expect(component.missing.isEmpty == true)
        #expect(component.unused.isEmpty == true)
        #expect(!entity.hasIssues)
    }

    @Test func formulaWithQuotedParameters() throws {
        // Formula "x" with parameter x connected
        let pg = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "population  growth", attributes: ["formula": "10"])
        let x = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "x", attributes: ["formula": "population_growth"])
        let y = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "y", attributes: ["formula": "{Population Growth}"])
        let z = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "z", attributes: ["formula": "{ Population growth }"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: pg.objectID, target: x.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: pg.objectID, target: y.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: pg.objectID, target: z.objectID)

        let world = try accept(draft)
        try update(world)

        let xEnt = try #require(world.entity(x.objectID))
        let xComp: ResolvedParameters = try #require(xEnt.component())
        #expect(xComp.connected["population_growth"] == pg.objectID)
        #expect(!xEnt.hasIssues)

        let yEnt = try #require(world.entity(y.objectID))
        let yComp: ResolvedParameters = try #require(yEnt.component())
        #expect(yComp.connected["population_growth"] == pg.objectID)
        #expect(!yEnt.hasIssues)

        let zEnt = try #require(world.entity(z.objectID))
        let zComp: ResolvedParameters = try #require(zEnt.component())
        #expect(zComp.connected["population_growth"] == pg.objectID)
        #expect(!zEnt.hasIssues)
    }

    @Test func formulaWithMissingParameter() throws {
        // Formula "x" without parameter connection
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "consumer", attributes: ["formula": "x"])

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(aux.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connected.isEmpty == true)
        #expect(component.missing == ["x"])
        #expect(component.unused.isEmpty == true)
        #expect(entity.hasIssue(identifier: IssueIdentifier.unknownParameter,
                                details: ["parameter": "x"]))
    }

    @Test func formulaWithUnusedParameter() throws {
        // Formula "x" with unused parameter "y" connected
        let x = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "x", attributes: ["formula": "10"])
        let y = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "y", attributes: ["formula": "20"])
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "consumer", attributes: ["formula": "x"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: x.objectID, target: aux.objectID)
        let unusedEdge = draft.createEdge(StockFlowDomain.Types.Parameter, origin: y.objectID, target: aux.objectID)

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(aux.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connected.count == 1)
        #expect(component.connected["x"] == x.objectID)
        #expect(component.connected["y"] == nil)
        #expect(component.missing.isEmpty == true)
        #expect(component.unused == [unusedEdge.objectID])
        #expect(entity.hasIssue(identifier: IssueIdentifier.unusedInput,
                                details: ["parameter": "y"]))
    }

    @Test func formulaWithMixedParameters() throws {
        // Formula "a + b" with: a correct, c unused, b missing
        let a = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "a", attributes: ["formula": "10"])
        let _ = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "b", attributes: ["formula": "20"])
        let c = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "c", attributes: ["formula": "30"])
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "consumer", attributes: ["formula": "a + b"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: a.objectID, target: aux.objectID)
        let edgeC = draft.createEdge(StockFlowDomain.Types.Parameter, origin: c.objectID, target: aux.objectID)
        // Note: b is created but not connected

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(aux.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connected.count == 1)
        #expect(component.connected["a"] == a.objectID)
        #expect(component.missing == ["b"])
        #expect(component.unused == [edgeC.objectID])
        #expect(entity.hasIssue(identifier: IssueIdentifier.unknownParameter,
                                details: ["parameter": "b"]))
        #expect(entity.hasIssue(identifier: IssueIdentifier.unusedInput,
                                details: ["parameter": "c"]))
    }

    @Test func formulaWithBuiltinVariable() throws {
        // Formula using "time" builtin - should not require connection
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "timer", attributes: ["formula": "time * 2"])

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(aux.objectID))
        let component: ResolvedParameters? = entity.component()
        #expect(component == nil, "No component needed when only builtins used")
        #expect(!entity.hasIssues)
    }

    @Test func formulaWithMultipleCorrectParameters() throws {
        // Formula "x + y + z" with all parameters connected
        let x = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "x", attributes: ["formula": "1"])
        let y = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "y", attributes: ["formula": "2"])
        let z = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "z", attributes: ["formula": "3"])
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "sum", attributes: ["formula": "x + y + z"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: x.objectID, target: aux.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: y.objectID, target: aux.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: z.objectID, target: aux.objectID)

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(aux.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connected.count == 3)
        #expect(component.connected["x"] == x.objectID)
        #expect(component.connected["y"] == y.objectID)
        #expect(component.connected["z"] == z.objectID)
        #expect(component.missing.isEmpty == true)
        #expect(component.unused.isEmpty == true)
        #expect(!entity.hasIssues)
    }

    // MARK: - Delay Tests

    @Test func delayWithoutParameter() throws {
        // Delay node with no parameter - should error
        let delay = draft.createNode(StockFlowDomain.Types.Delay, name: "delayed", attributes: ["delay_duration": 5])

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(delay.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connectedUnnamed.isEmpty == true)
        #expect(component.missingUnnamed == 1)
        #expect(entity.hasIssue(identifier: IssueIdentifier.missingRequiredParameter))
    }

    @Test func delayWithOneParameter() throws {
        // Delay node with one parameter - correct
        let source = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "source", attributes: ["formula": "100"])
        let delay = draft.createNode(StockFlowDomain.Types.Delay, name: "delayed", attributes: ["delay_duration": 5])
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: source.objectID, target: delay.objectID)

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(delay.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.connectedUnnamed == [source.objectID])
        #expect(component.missingUnnamed == 0)
        #expect(component.unused.isEmpty == true)
        #expect(!entity.hasIssues)
    }

    @Test func delayWithTwoParameters() throws {
        let source1 = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "source1", attributes: ["formula": "100"])
        let source2 = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "source2", attributes: ["formula": "100"])
        let delay = draft.createNode(StockFlowDomain.Types.Delay, name: "delayed", attributes: ["delay_duration": 5])
        let edge1 = draft.createEdge(StockFlowDomain.Types.Parameter, origin: source1.objectID, target: delay.objectID)
        let edge2 = draft.createEdge(StockFlowDomain.Types.Parameter, origin: source2.objectID, target: delay.objectID)

        let world = try accept(draft)
        try update(world)

        let entity = try #require(world.entity(delay.objectID))
        let component: ResolvedParameters = try #require(entity.component())
        #expect(component.unused == [edge1.objectID, edge2.objectID])
        #expect(entity.hasIssue(identifier: IssueIdentifier.tooManyParameters))
    }

    // MARK: - Other auxiliaries

    @Test func correctOneParameterAuxiliaries() throws {
        let source = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "source", attributes: ["formula": "100"])
        let gf = draft.createNode(StockFlowDomain.Types.GraphicalFunction, name: "lookup")
        let delay = draft.createNode(StockFlowDomain.Types.Delay, name: "delayed", attributes: ["delay_duration": 5])
        let smooth = draft.createNode(StockFlowDomain.Types.Smooth, name: "smoothed", attributes: ["window_time": 5])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: source.objectID, target: gf.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: source.objectID, target: delay.objectID)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: source.objectID, target: smooth.objectID)

        let world = try accept(draft)
        try update(world)

        let gfEnt = try #require(world.entity(gf.objectID))
        let gfComp: ResolvedParameters = try #require(gfEnt.component())
        #expect(gfComp.connectedUnnamed == [source.objectID])
        #expect(!gfEnt.hasIssues)
        
        let delayEnt = try #require(world.entity(delay.objectID))
        let delayComp: ResolvedParameters = try #require(delayEnt.component())
        #expect(delayComp.connectedUnnamed == [source.objectID])
        #expect(!delayEnt.hasIssues)

        let smoothEnt = try #require(world.entity(smooth.objectID))
        let smoothComp: ResolvedParameters = try #require(smoothEnt.component())
        #expect(smoothComp.connectedUnnamed == [source.objectID])
        #expect(!smoothEnt.hasIssues)
    }
}
