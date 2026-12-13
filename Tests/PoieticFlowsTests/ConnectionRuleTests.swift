//
//  Test.swift
//  poietic-core
//
//  Created by Stefan Urbanek on 20/02/2025.
//

import Testing
@testable import PoieticCore
@testable import PoieticFlows

@Suite struct ConnectionRuleTest {
    let metamodel: Metamodel
    let design: Design
    let checker: ConstraintChecker
    let transaction: Transaction
    let draft: CompositeDraft

    init() throws {
        self.metamodel = StockFlowDomain.StockFlowBaseMetamodel
        self.design = Design(metamodel: self.metamodel)
        self.transaction = design.beginTransaction()
        self.draft = transaction.createComposite()
        self.checker = ConstraintChecker(metamodel)
    }
    
    @Test func validParameterEdges() async throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock)
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary)
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate)
        
        let aux_aux = draft.createEdge(StockFlowDomain.Types.Parameter, origin: aux.objectID, target: aux.objectID)
        try checker.validate(edge: draft.edge(aux_aux.objectID)!, in: draft)
        
        let stock_aux = draft.createEdge(StockFlowDomain.Types.Parameter, origin: stock.objectID, target: aux.objectID)
        try checker.validate(edge: draft.edge(stock_aux.objectID)!, in: draft)
        
        let flow_aux = draft.createEdge(StockFlowDomain.Types.Parameter, origin: flow.objectID, target: aux.objectID)
        try checker.validate(edge: draft.edge(flow_aux.objectID)!, in: draft)
        
        let aux_flow = draft.createEdge(StockFlowDomain.Types.Parameter, origin: aux.objectID, target: flow.objectID)
        try checker.validate(edge: draft.edge(aux_flow.objectID)!, in: draft)
        
        let stock_flow = draft.createEdge(StockFlowDomain.Types.Parameter, origin: stock.objectID, target: flow.objectID)
        try checker.validate(edge: draft.edge(stock_flow.objectID)!, in: draft)
        
        let flow_flow = draft.createEdge(StockFlowDomain.Types.Parameter, origin: flow.objectID, target: flow.objectID)
        try checker.validate(edge: draft.edge(flow_flow.objectID)!, in: draft)
    }
    
    @Test func validateFlowEdges() async throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock)
        let inflow = draft.createNode(StockFlowDomain.Types.FlowRate)
        let outflow = draft.createNode(StockFlowDomain.Types.FlowRate)

        let stock_outflow = draft.createEdge(StockFlowDomain.Types.Flow, origin: stock.objectID, target: outflow.objectID)
        try checker.validate(edge: draft.edge(stock_outflow.objectID)!, in: draft)

        let inflow_stock = draft.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: stock.objectID)
        try checker.validate(edge: draft.edge(inflow_stock.objectID)!, in: draft)

        let inflow_outflow = draft.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: outflow.objectID)
        #expect {
            try checker.validate(edge: draft.edge(inflow_outflow.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            switch error {
            case .noRuleSatisfied: return true
            default: return false
            }
        }

        let stock_stock = draft.createEdge(StockFlowDomain.Types.Flow, origin: stock.objectID, target: stock.objectID)
        #expect {
            try checker.validate(edge: draft.edge(stock_stock.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            switch error {
            case .noRuleSatisfied: return true
            default: return false
            }
        }

    }
    @Test func cloud() async throws {
        let cloud1 = draft.createNode(StockFlowDomain.Types.Cloud)
        let cloud2 = draft.createNode(StockFlowDomain.Types.Cloud)
        let inflow = draft.createNode(StockFlowDomain.Types.FlowRate)
        let outflow = draft.createNode(StockFlowDomain.Types.FlowRate)

        let inflow_cloud = draft.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: cloud1.objectID)
        try checker.validate(edge: draft.edge(inflow_cloud.objectID)!, in: draft)

        let cloud_outflow = draft.createEdge(StockFlowDomain.Types.Flow, origin: cloud2.objectID, target: outflow.objectID)
        try checker.validate(edge: draft.edge(cloud_outflow.objectID)!, in: draft)
    }

//    @Test
    func inOutCloud() async throws {
        let cloud = draft.createNode(StockFlowDomain.Types.Cloud)
        let inflow = draft.createNode(StockFlowDomain.Types.FlowRate)
        let outflow = draft.createNode(StockFlowDomain.Types.FlowRate)

        let _ = draft.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: cloud.objectID)
        let cloud_outflow = draft.createEdge(StockFlowDomain.Types.Flow, origin: cloud.objectID, target: outflow.objectID)
        #expect {
            try checker.validate(edge: draft.edge(cloud_outflow.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            switch error {
            case .edgeNotAllowed: return true
            default: return false
            }
        }
    }


//    @Test func invalidParameterEdges() async throws {
//        let plane = design.createFrame()
//        let stock = plane.createNode(.Stock)
//        let aux = plane.createNode(.Auxiliary)
//        let flow = plane.createNode(.FlowRate)
//        
//        let aux_stock = plane.createEdge(.Parameter, origin: aux.id, target: stock.id)
//        #expect(throws: EdgeRuleViolation.noSatisfiedRule(.Parameter)) {
//            try checker.validate(edge: plane.edge(aux_stock.id), in: plane)
//        }
//        
//        
//        let stock_stock = plane.createEdge(.Parameter, origin: stock.id, target: stock.id)
//        #expect(throws: EdgeRuleViolation.noSatisfiedRule(.Parameter)) {
//            try checker.validate(edge: plane.edge(stock_stock.id), in: plane)
//        }
//        
//        let flow_stock = plane.createEdge(.Parameter, origin: flow.id, target: stock.id)
//        #expect(throws: EdgeRuleViolation.noSatisfiedRule(.Parameter)) {
//            try checker.validate(edge: plane.edge(flow_stock.id), in: plane)
//        }
//    }
    
    @Test func graphicalFunctionOneParameter() async throws {
        let gf = draft.createNode(StockFlowDomain.Types.GraphicalFunction)
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary)

        let param1 = draft.createEdge(StockFlowDomain.Types.Parameter, origin: aux, target: gf)
        try checker.validate(edge: draft.edge(param1.objectID)!, in: draft)

        let param2 = draft.createEdge(StockFlowDomain.Types.Parameter, origin: aux, target: gf)
        #expect {
            try checker.validate(edge: draft.edge(param2.objectID)!, in: draft)
        }
        throws: {
            guard let error = $0 as? EdgeRuleViolation else {
                return false
            }
            guard case let .cardinalityViolation(rule, dir) = error else {
                return false
            }
            return rule.type.matches(StockFlowDomain.Types.Parameter) && dir == .incoming
        }
    }
}
