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
    
    init() throws {
        self.metamodel = StockFlowDomain.StockFlowBaseMetamodel
        self.design = Design(metamodel: self.metamodel)
        self.checker = ConstraintChecker(metamodel)
    }
    
    @Test func validParameterEdges() async throws {
        let frame = design.createVersion()
        let stock = frame.createNode(StockFlowDomain.Types.Stock)
        let aux = frame.createNode(StockFlowDomain.Types.Auxiliary)
        let flow = frame.createNode(StockFlowDomain.Types.FlowRate)
        
        let aux_aux = frame.createEdge(StockFlowDomain.Types.Parameter, origin: aux.objectID, target: aux.objectID)
        try checker.validate(edge: frame.edge(aux_aux.objectID)!, in: frame)
        
        let stock_aux = frame.createEdge(StockFlowDomain.Types.Parameter, origin: stock.objectID, target: aux.objectID)
        try checker.validate(edge: frame.edge(stock_aux.objectID)!, in: frame)
        
        let flow_aux = frame.createEdge(StockFlowDomain.Types.Parameter, origin: flow.objectID, target: aux.objectID)
        try checker.validate(edge: frame.edge(flow_aux.objectID)!, in: frame)
        
        let aux_flow = frame.createEdge(StockFlowDomain.Types.Parameter, origin: aux.objectID, target: flow.objectID)
        try checker.validate(edge: frame.edge(aux_flow.objectID)!, in: frame)
        
        let stock_flow = frame.createEdge(StockFlowDomain.Types.Parameter, origin: stock.objectID, target: flow.objectID)
        try checker.validate(edge: frame.edge(stock_flow.objectID)!, in: frame)
        
        let flow_flow = frame.createEdge(StockFlowDomain.Types.Parameter, origin: flow.objectID, target: flow.objectID)
        try checker.validate(edge: frame.edge(flow_flow.objectID)!, in: frame)
    }
    
    @Test func validateFlowEdges() async throws {
        let frame = design.createVersion()
        let stock = frame.createNode(StockFlowDomain.Types.Stock)
        let inflow = frame.createNode(StockFlowDomain.Types.FlowRate)
        let outflow = frame.createNode(StockFlowDomain.Types.FlowRate)

        let stock_outflow = frame.createEdge(StockFlowDomain.Types.Flow, origin: stock.objectID, target: outflow.objectID)
        try checker.validate(edge: frame.edge(stock_outflow.objectID)!, in: frame)

        let inflow_stock = frame.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: stock.objectID)
        try checker.validate(edge: frame.edge(inflow_stock.objectID)!, in: frame)

        let inflow_outflow = frame.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: outflow.objectID)
        #expect {
            try checker.validate(edge: frame.edge(inflow_outflow.objectID)!, in: frame)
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

        let stock_stock = frame.createEdge(StockFlowDomain.Types.Flow, origin: stock.objectID, target: stock.objectID)
        #expect {
            try checker.validate(edge: frame.edge(stock_stock.objectID)!, in: frame)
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
        let frame = design.createVersion()
        let cloud1 = frame.createNode(StockFlowDomain.Types.Cloud)
        let cloud2 = frame.createNode(StockFlowDomain.Types.Cloud)
        let inflow = frame.createNode(StockFlowDomain.Types.FlowRate)
        let outflow = frame.createNode(StockFlowDomain.Types.FlowRate)

        let inflow_cloud = frame.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: cloud1.objectID)
        try checker.validate(edge: frame.edge(inflow_cloud.objectID)!, in: frame)

        let cloud_outflow = frame.createEdge(StockFlowDomain.Types.Flow, origin: cloud2.objectID, target: outflow.objectID)
        try checker.validate(edge: frame.edge(cloud_outflow.objectID)!, in: frame)
    }

//    @Test
    func inOutCloud() async throws {
        let frame = design.createVersion()
        let cloud = frame.createNode(StockFlowDomain.Types.Cloud)
        let inflow = frame.createNode(StockFlowDomain.Types.FlowRate)
        let outflow = frame.createNode(StockFlowDomain.Types.FlowRate)

        let _ = frame.createEdge(StockFlowDomain.Types.Flow, origin: inflow.objectID, target: cloud.objectID)
        let cloud_outflow = frame.createEdge(StockFlowDomain.Types.Flow, origin: cloud.objectID, target: outflow.objectID)
        #expect {
            try checker.validate(edge: frame.edge(cloud_outflow.objectID)!, in: frame)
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
        let frame = design.createVersion()
        let gf = frame.createNode(StockFlowDomain.Types.GraphicalFunction)
        let aux = frame.createNode(StockFlowDomain.Types.Auxiliary)

        let param1 = frame.createEdge(StockFlowDomain.Types.Parameter, origin: aux, target: gf)
        try checker.validate(edge: frame.edge(param1.objectID)!, in: frame)

        let param2 = frame.createEdge(StockFlowDomain.Types.Parameter, origin: aux, target: gf)
        #expect {
            try checker.validate(edge: frame.edge(param2.objectID)!, in: frame)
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
