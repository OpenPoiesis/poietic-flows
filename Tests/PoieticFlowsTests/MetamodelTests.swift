//
//  File.swift
//  
//
//  Created by Stefan Urbanek on 09/07/2023.
//

import Testing
@testable import PoieticFlows
@testable import PoieticCore


@Suite struct FlowsMetamodelTest {
    let design: Design
    let draft: CompositeDraft
    let checker: ConstraintChecker

    init() throws {
        self.design = Design(metamodel: StockFlowDomain.StockFlowMetamodel)
        let transaction = design.beginTransaction()
        self.draft = transaction.createComposite()
        self.checker = ConstraintChecker(design.metamodel)
    }
    

    @Test func testUniqueNames() throws {
        for type in StockFlowDomain.StockFlowMetamodel.types {
            var attributes: [String:[String]] = [:]

            for trait in type.traits {
                for attribute in trait.attributes {
                    attributes[attribute.name, default: []].append(trait.name)
                }
            }
            for (_, traits) in attributes {
                #expect(traits.count <= 1)
            }
        }
    }
    
    @Test func metamodelTypeTraits() throws {
        let metamodel = StockFlowDomain.StockFlowMetamodel
        for type in metamodel.types {
            for trait in type.traits {
                #expect(metamodel.trait(name: trait.name) != nil, "Type \(type.name) requires missing trait \(trait.name)")
            }
        }
    }
    
    @Test func constraintStockFlowRate() throws {
        let a = draft.createNode(StockFlowDomain.Types.Stock, name: "a", attributes: ["formula": "0"])
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate, name: "f", attributes: ["formula": "0"])
        let b = draft.createNode(StockFlowDomain.Types.Stock, name: "b", attributes: ["formula": "0"])
        draft.createEdge(StockFlowDomain.Types.Flow, origin: a, target: flow)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flow, target: b)
        try checker.validate(draft)
    }
    @Test func constraintStockFlowRateFlowFlow() throws {
        let a = draft.createNode(StockFlowDomain.Types.Stock, name: "a", attributes: ["formula": "0"])
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate, name: "f", attributes: ["formula": "0"])
        let b = draft.createNode(StockFlowDomain.Types.Stock, name: "b", attributes: ["formula": "0"])
        let e1 = draft.createEdge(StockFlowDomain.Types.Flow, origin: a, target: b)
        let e2 = draft.createEdge(StockFlowDomain.Types.Flow, origin: flow, target: flow)
        // plane.createEdge(.Flow, origin: flow, target: b)
        let result = checker.diagnose(draft)
        #expect(result.edgeRuleViolations.count == 2)
        let err1 = try #require(result.edgeRuleViolations[e1.objectID]?.first)
        let err2 = try #require(result.edgeRuleViolations[e2.objectID]?.first)
        // NOTE: error cases are not comparable here
        switch (err1, err2) {
        case (.noRuleSatisfied, .noRuleSatisfied): #expect(true)
        default: Issue.record("Error \(err1) is not equal to expected \(err2)")
        }
    }
}
