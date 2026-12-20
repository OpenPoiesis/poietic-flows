//
//  StockFlowSystemTests.swift
//  poietic-flows
//
//  Created by Stefan Urbanek on 05/11/2025.
//

import Testing
@testable import PoieticFlows
@testable import PoieticCore

@Suite struct FlowTopologySystemTests {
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

    // MARK: - Basic Sanity Tests

    @Test func isolatedFlowRate() throws {
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "isolated")

        let world = try accept(draft)
        try StockFlowTopologySystem.update(world)

        let component: FlowRate = try #require(world.entity(flowRate.objectID)?.component())
        #expect(component.drainsStock == nil)
        #expect(component.fillsStock == nil)
    }

    // MARK: - Single Connection Scenarios

    @Test func flowRateDrainingStock() throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock,name: "stock")
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "drain")
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stock, target: flowRate)

        let world = try accept(draft)
        try StockFlowTopologySystem.update(world)

        let component: FlowRate = try #require(world.entity(flowRate.objectID)?.component())
        #expect(component.drainsStock == stock.objectID)
        #expect(component.fillsStock == nil)
    }

    @Test func flowRateFillingStock() throws {
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "fill")
        let stock = draft.createNode(StockFlowDomain.Types.Stock, name: "stock")
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flowRate, target: stock)

        let world = try accept(draft)
        try StockFlowTopologySystem.update(world)

        let component: FlowRate = try #require(world.entity(flowRate.objectID)?.component())
        #expect(component.drainsStock == nil)
        #expect(component.fillsStock == stock.objectID)
    }

    @Test func flowRateBetweenStocks() throws {
        let source = draft.createNode(StockFlowDomain.Types.Stock, name: "source")
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "transfer")
        let target = draft.createNode(StockFlowDomain.Types.Stock, name: "target")

        draft.createEdge(StockFlowDomain.Types.Flow, origin: source, target: flowRate)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flowRate, target: target)

        let world = try accept(draft)
        try StockFlowTopologySystem.update(world)

        let component: FlowRate = try #require(world.entity(flowRate.objectID)?.component())
        #expect(component.drainsStock == source.objectID)
        #expect(component.fillsStock == target.objectID)
    }

    @Test func flowRateBetweenClouds() throws {
        let source = draft.createNode(StockFlowDomain.Types.Cloud, name: "source")
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "transfer")
        let target = draft.createNode(StockFlowDomain.Types.Cloud, name: "target")

        draft.createEdge(StockFlowDomain.Types.Flow, origin: source, target: flowRate)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flowRate, target: target)

        let world = try accept(draft)
        try StockFlowTopologySystem.update(world)

        let component: FlowRate = try #require(world.entity(flowRate.objectID)?.component())
        #expect(component.drainsStock == source.objectID)
        #expect(component.fillsStock == target.objectID)
    }

    // MARK: - Priority Handling

    @Test func flowRateWithExplicitPriority() throws {
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "priority_flow", attributes: ["priority": 5])

        let world = try accept(draft)
        try StockFlowTopologySystem.update(world)

        let component: FlowRate = try #require(world.entity(flowRate.objectID)?.component())
    }
}

@Suite struct StockTopologySystemTests {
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
    
    // MARK: - Basic Sanity Tests
    
    @Test func isolatedStock() throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock, name: "isolated")
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let component: Stock = try #require(world.entity(stock.objectID)?.component())
        #expect(component.inflowRates.isEmpty)
        #expect(component.outflowRates.isEmpty)
        #expect(component.inflowStocks.isEmpty)
        #expect(component.outflowStocks.isEmpty)
        #expect(component.allowsNegative == false)
    }
    
    // MARK: - Single Flow Scenarios
    
    @Test func stockWithOneInflow() throws {
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "inflow")
        let stock = draft.createNode(StockFlowDomain.Types.Stock, name: "stock")
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flowRate, target: stock)
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let component: Stock = try #require(world.entity(stock.objectID)?.component())
        #expect(component.inflowRates == [flowRate.objectID])
        #expect(component.outflowRates.isEmpty)
        #expect(component.inflowStocks.isEmpty)
        #expect(component.outflowStocks.isEmpty)
    }
    
    @Test func stockWithOneOutflow() throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock, name: "stock")
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "outflow")
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stock, target: flowRate)
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let component: Stock = try #require(world.entity(stock.objectID)?.component())
        #expect(component.inflowRates.isEmpty)
        #expect(component.outflowRates == [flowRate.objectID])
        #expect(component.inflowStocks.isEmpty)
        #expect(component.outflowStocks.isEmpty)
    }
    
    @Test func stockWithInflowAndOutflow() throws {
        let inflow = draft.createNode(StockFlowDomain.Types.FlowRate, name: "inflow")
        let stock = draft.createNode(StockFlowDomain.Types.Stock, name: "stock")
        let outflow = draft.createNode(StockFlowDomain.Types.FlowRate, name: "outflow")
        
        draft.createEdge(StockFlowDomain.Types.Flow, origin: inflow, target: stock)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stock, target: outflow)
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let component: Stock = try #require(world.entity(stock.objectID)?.component())
        #expect(component.inflowRates == [inflow.objectID])
        #expect(component.outflowRates == [outflow.objectID])
        #expect(component.inflowStocks.isEmpty)
        #expect(component.outflowStocks.isEmpty)
    }
    
    // MARK: - Multiple Flow Scenarios
    
    @Test func stockWithMultipleInflowsAndOutflows() throws {
        let inflow1 = draft.createNode(StockFlowDomain.Types.FlowRate, name: "inflow1")
        let inflow2 = draft.createNode(StockFlowDomain.Types.FlowRate, name: "inflow2")
        let stock = draft.createNode(StockFlowDomain.Types.Stock, name: "stock")
        let outflow1 = draft.createNode(StockFlowDomain.Types.FlowRate, name: "outflow1")
        let outflow2 = draft.createNode(StockFlowDomain.Types.FlowRate, name: "outflow2")
        
        draft.createEdge(StockFlowDomain.Types.Flow, origin: inflow1, target: stock)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: inflow2, target: stock)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stock, target: outflow1)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stock, target: outflow2)
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let component: Stock = try #require(world.entity(stock.objectID)?.component())
        #expect(component.inflowRates.count == 2)
        #expect(component.inflowRates.contains(inflow1.objectID))
        #expect(component.inflowRates.contains(inflow2.objectID))
        #expect(component.outflowRates.count == 2)
        #expect(component.outflowRates.contains(outflow1.objectID))
        #expect(component.outflowRates.contains(outflow2.objectID))
    }
    
    // MARK: - Transitive Stock Relationships
    
    @Test func twoStocksConnectedByFlow() throws {
        let stockA = draft.createNode(StockFlowDomain.Types.Stock, name: "A")
        let flowRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "transfer")
        let stockB = draft.createNode(StockFlowDomain.Types.Stock, name: "B")
        
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stockA, target: flowRate)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flowRate, target: stockB)
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let compA: Stock = try #require(world.entity(stockA.objectID)?.component())
        #expect(compA.outflowRates == [flowRate.objectID])
        #expect(compA.outflowStocks == [stockB.objectID])
        #expect(compA.inflowStocks.isEmpty)
        
        let compB: Stock = try #require(world.entity(stockB.objectID)?.component())
        #expect(compB.inflowRates == [flowRate.objectID])
        #expect(compB.inflowStocks == [stockA.objectID])
        #expect(compB.outflowStocks.isEmpty)
    }
    
    @Test func chainOfThreeStocks() throws {
        // A → flowAB → B → flowBC → C
        let stockA = draft.createNode(StockFlowDomain.Types.Stock, name: "A")
        let flowAB = draft.createNode(StockFlowDomain.Types.FlowRate, name: "AB")
        let stockB = draft.createNode(StockFlowDomain.Types.Stock, name: "B")
        let flowBC = draft.createNode(StockFlowDomain.Types.FlowRate, name: "BC")
        let stockC = draft.createNode(StockFlowDomain.Types.Stock, name: "C")
        
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stockA, target: flowAB)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flowAB, target: stockB)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stockB, target: flowBC)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flowBC, target: stockC)
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)
        
        let compA: Stock = try #require(world.entity(stockA.objectID)?.component())
        #expect(compA.inflowStocks.isEmpty)
        #expect(compA.outflowStocks == [stockB.objectID])
        
        let compB: Stock = try #require(world.entity(stockB.objectID)?.component())
        #expect(compB.inflowStocks == [stockA.objectID])
        #expect(compB.outflowStocks == [stockC.objectID])
        
        let compC: Stock = try #require(world.entity(stockC.objectID)?.component())
        #expect(compC.inflowStocks == [stockB.objectID])
        #expect(compC.outflowStocks.isEmpty)
    }
    
    @Test func stockCycle() throws {
        let stockA = draft.createNode(StockFlowDomain.Types.Stock, name: "A")
        let rateAB = draft.createNode(StockFlowDomain.Types.FlowRate, name: "AB")
        let stockB = draft.createNode(StockFlowDomain.Types.Stock, name: "B")
        let rateBA = draft.createNode(StockFlowDomain.Types.FlowRate, name: "BA")
        
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stockA, target: rateAB)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: rateAB, target: stockB)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: stockB, target: rateBA)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: rateBA, target: stockA)
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let compA: Stock = try #require(world.entity(stockA.objectID)?.component())
        #expect(compA.outflowRates == [rateAB.objectID])
        #expect(compA.outflowStocks == [stockB.objectID])
        #expect(compA.inflowRates == [rateBA.objectID])
        #expect(compA.inflowStocks == [stockB.objectID])
        
        let compB: Stock = try #require(world.entity(stockB.objectID)?.component())
        #expect(compB.inflowRates == [rateAB.objectID])
        #expect(compB.inflowStocks == [stockA.objectID])
        #expect(compB.outflowRates == [rateBA.objectID])
        #expect(compB.outflowStocks == [stockA.objectID])
    }
    
    // MARK: - Attribute Handling
    
    @Test func stockWithAllowsNegativeTrue() throws {
        let stockNeg = draft.createNode(StockFlowDomain.Types.Stock, name: "stock1", attributes: ["allows_negative": true])
        let stockNotNeg = draft.createNode(StockFlowDomain.Types.Stock, name: "stock2", attributes: ["allows_negative": false])
        
        let world = try accept(draft)
        
        try StockFlowTopologySystem.update(world)

        let component1: Stock = try #require(world.entity(stockNeg.objectID)?.component())
        #expect(component1.allowsNegative == true)
        let component2: Stock = try #require(world.entity(stockNotNeg.objectID)?.component())
        #expect(component2.allowsNegative == false)
    }
}
