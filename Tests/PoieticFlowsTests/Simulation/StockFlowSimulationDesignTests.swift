//
//  StockFlowSimulationDesignTests.swift
//  PoieticFlows
//
//  Tests that exercise the simulation through a full design: object creation,
//  planning, and integration. Node-type and error-behaviour tests that are not
//  covered by the fixture-based unit tests in this directory.
//

import Testing
@testable import PoieticFlows
@testable import PoieticCore

@Suite struct StockFlowSimulationDesignTests {
    let solverType: StockFlowSimulation.SolverType
    let design: Design
    let transaction: Transaction
    let draft: CompositeDraft
    let world: World

    init() throws {
        self.solverType = .euler
        self.design = Design(metamodel: StockFlowDomain.StockFlowMetamodel)
        self.transaction = design.beginTransaction()
        self.draft = transaction.createComposite()
        self.world = World(design: design)
        self.world.addSchedule(Schedule(
            label: PlaneChangeSchedule.self,
            systems: SimulationPlanningSystems
        ))
    }

    func accept() throws -> SimulationPlan {
        try design.commit(transaction)
        let composite = try #require(design.compositeVersion(draft.id))
        world.setVersion(composite)
        try world.run(schedule: PlaneChangeSchedule.self)
        let plan: SimulationPlan = try #require(world.singleton())
        return plan
    }

    func run(_ plan: SimulationPlan,
             settings: SimulationSettings? = nil,
             parameters: ScenarioParameters? = nil)
    throws (SimulationError) -> SimulationState {
        let settings = settings ?? SimulationSettings()
        let parameters = parameters ?? ScenarioParameters()

        let simulation = StockFlowSimulation(plan, solver: solverType)
        var state = try simulation.initialize(time: settings.initialTime,
                                              timeDelta: settings.timeDelta,
                                              parameters: parameters.values)

        var step: UInt = 1

        while step <= settings.steps {
            let newState = try simulation.step(state)
            state = newState
            step += 1
        }

        return state
    }

    @Test mutating func timeDependentExpression() throws {
        let t = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "t", attributes: ["formula": "time"])

        let plan = try self.accept()
        let state = try self.run(plan, settings: SimulationSettings(initialTime: 1.0,
                                                                    endTime: 1.0))

        #expect(state[plan.variableReference(t)!] == 1.0)

        let state2 = try self.run(plan, settings: SimulationSettings(initialTime: 1.0,
                                                                     timeDelta: 10.0,
                                                                     endTime: 21.0))

        #expect(state2[plan.variableReference(t)!] == 21.0)
    }

    @Test mutating func cloudOutflow() throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock,
                                     name: "stock",
                                     attributes: ["formula": "10",
                                                  "allows_negative": false])
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate,
                                    name: "flow",
                                    attributes: ["formula": "100"])
        let cloud = draft.createNode(StockFlowDomain.Types.Cloud,
                                     name: "cloud")

        draft.createEdge(StockFlowDomain.Types.Flow, origin: stock, target: flow)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flow, target: cloud)

        let plan = try accept()

        let sim = StockFlowSimulation(plan)
        let state = try sim.initialize()
        let result = try sim.step(state)

        #expect(result[plan.variableReference(stock)!] == 0)
    }

    @Test mutating func cloudInflow() throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock,
                                     name: "stock",
                                     attributes: ["formula": "0",
                                                  "allows_negative": false])
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate,
                                    name: "flow",
                                    attributes: ["formula": "100"])
        let cloud = draft.createNode(StockFlowDomain.Types.Cloud,
                                     name: "cloud")

        draft.createEdge(StockFlowDomain.Types.Flow, origin: flow, target: stock)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: cloud, target: flow)

        let plan = try accept()

        let sim = StockFlowSimulation(plan)
        let state = try sim.initialize()
        let result = try sim.step(state)

        #expect(result[plan.variableReference(stock)!] == 100)
    }

    @Test mutating func nonNegativeToTwo() throws {
        let source = draft.createNode(StockFlowDomain.Types.Stock,
                                      name: "stock",
                                      attributes: ["formula": "12",
                                                   "allows_negative": false])

        let a = draft.createNode(StockFlowDomain.Types.Stock, name: "a", attributes: ["formula": "0"])
        let b = draft.createNode(StockFlowDomain.Types.Stock, name: "b", attributes: ["formula": "0"])
        let aRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "a_rate", attributes: ["formula": "10"])
        let bRate = draft.createNode(StockFlowDomain.Types.FlowRate, name: "b_rate", attributes: ["formula": "20"])

        draft.createEdge(StockFlowDomain.Types.Flow, origin: source, target: aRate)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: aRate, target: a)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: source, target: bRate)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: bRate, target: b)

        let plan = try accept()

        let sim = StockFlowSimulation(plan)
        let state = try sim.initialize()
        let state2 = try sim.step(state)
        #expect(state2[plan.variableReference(a)!] == 4.0)
        #expect(state2[plan.variableReference(b)!] == 8.0)
    }

    @Test mutating func compute() throws {
        let kettle = draft.createNode(StockFlowDomain.Types.Stock, name: "kettle", attributes: ["formula": "1000"])
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate, name: "pour", attributes: ["formula": "100"])
        let cup = draft.createNode(StockFlowDomain.Types.Stock, name: "cup", attributes: ["formula": "0"])

        draft.createEdge(StockFlowDomain.Types.Flow, origin: kettle, target: flow)
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flow, target: cup)

        let plan = try accept()

        let sim = StockFlowSimulation(plan)
        let state = try sim.initialize()

        let state2 = try sim.step(state)
        #expect(state2[plan.variableReference(kettle)!] == 900.0)
        #expect(state2[plan.variableReference(cup)!] == 100.0)

        let state3 = try sim.step(state2)
        #expect(state3[plan.variableReference(kettle)!] == 800.0)
        #expect(state3[plan.variableReference(cup)!] == 200.0)
    }

    @Test mutating func graphicalFunction() throws {
        let p1 = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "p1", attributes: ["formula": "0"])
        let g1 = draft.createNode(StockFlowDomain.Types.GraphicalFunction, name: "g1")
        let p2 = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "p2", attributes: ["formula": "0"])
        let points = [Point(0.0, 10.0), Point(1.0, 10.0)]
        let g2 = draft.createNode(StockFlowDomain.Types.GraphicalFunction, name: "g2",
                                  attributes: ["graphical_function_points": Variant(points)])
        let aux = draft.createNode(StockFlowDomain.Types.Auxiliary, name: "a", attributes: ["formula": "g1 + g2"])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: g1, target: aux)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: g2, target: aux)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: p1, target: g1)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: p2, target: g2)

        let plan = try accept()

        let sim = StockFlowSimulation(plan)
        let state = try sim.initialize()

        #expect(state[plan.variableReference(g1)!] == 0.0)
        #expect(state[plan.variableReference(g2)!] == 10.0)
        #expect(state[plan.variableReference(aux)!] == 10.0)
    }

    @Test mutating func delay() throws {
        let input = draft.createNode(StockFlowDomain.Types.Auxiliary,
                                     name: "input",
                                     attributes: ["formula": "10"])
        let delay0 = draft.createNode(StockFlowDomain.Types.Delay,
                                      name: "delay0",
                                      attributes: [ "delay_duration": 0, "initial_value": 0.0, ])
        let delay1 = draft.createNode(StockFlowDomain.Types.Delay,
                                      name: "delay1",
                                      attributes: [ "delay_duration": 1, "initial_value": 0.0, ])
        let delay3 = draft.createNode(StockFlowDomain.Types.Delay,
                                      name: "delay3",
                                      attributes: [ "delay_duration": 3, "initial_value": 0.0, ])

        draft.createEdge(StockFlowDomain.Types.Parameter, origin: input, target: delay0)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: input, target: delay1)
        draft.createEdge(StockFlowDomain.Types.Parameter, origin: input, target: delay3)

        let plan = try accept()

        let sim = StockFlowSimulation(plan)
        let state = try sim.initialize()

        // Init 0
        #expect(try state.doubleValue(at: plan.variableReference(delay0)!) == 0.0)
        #expect(try state.doubleValue(at: plan.variableReference(delay1)!) == 0.0)
        #expect(try state.doubleValue(at: plan.variableReference(delay3)!) == 0.0)

        // Step 1
        let state1 = try sim.step(state)
        #expect(state1[plan.variableReference(delay0)!] == 10.0)
        #expect(state1[plan.variableReference(delay1)!] == 0.0)
        #expect(state1[plan.variableReference(delay3)!] == 0.0)

        // Step 2
        let state2 = try sim.step(state1)
        #expect(state2[plan.variableReference(delay0)!] == 10.0)
        #expect(state2[plan.variableReference(delay1)!] == 10.0)
        #expect(state2[plan.variableReference(delay3)!] == 0.0)

        // Step 3
        let state3 = try sim.step(state2)
        #expect(state3[plan.variableReference(delay0)!] == 10.0)
        #expect(state3[plan.variableReference(delay1)!] == 10.0)
        #expect(state3[plan.variableReference(delay3)!] == 0.0)

        // Step 4
        let state4 = try sim.step(state3)
        #expect(state4[plan.variableReference(delay0)!] == 10.0)
        #expect(state4[plan.variableReference(delay1)!] == 10.0)
        #expect(state4[plan.variableReference(delay3)!] == 10.0)
    }

    @Test mutating func divByZeroFlow() throws {
        let stock = draft.createNode(StockFlowDomain.Types.Stock,
                                     name: "stock",
                                     attributes: ["formula": "0"])
        let flow = draft.createNode(StockFlowDomain.Types.FlowRate,
                                    name: "flow",
                                    attributes: ["formula": "1 / 0"])
        draft.createEdge(StockFlowDomain.Types.Flow, origin: flow, target: stock)

        let plan = try accept()

        let sim = StockFlowSimulation(plan)
        let state = try sim.initialize()
        let state1 = try sim.step(state)
        let value: Double = try state1[plan.variableReference(stock)!].doubleValue()
        #expect(value.isInfinite)
    }
}
