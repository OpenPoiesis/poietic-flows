//
//  PresentationSystems.swift
//  poietic-flows
//
//  Created by Stefan Urbanek on 03/11/2025.
//

import PoieticCore


// TODO: Move to Core/Presentation, with all related structures

/// System that populates chart and chart series entities.
///
/// - **Input:** Nodes of type `Chart` and `ChartSeries`
/// - **Output:**
///     - Create `Chart` component for each chart entity
///     - `ChartSeries` for chart series entities, connects to chart with `ChildOf` relationship.
/// - **Forgiveness:** Ignore entities where relationships can not be satisfied (missing objects).
///

public struct ChartResolutionSystem: System {
    public static let dependencies: [SystemDependency] = [
        .after(VisualMetadataSystem.self),
    ]

    public static func update(_ world: World) throws (InternalSystemError) {
        guard let plane = world.plane else { return }

        processCharts(world, plane: plane)
        processSeries(world, plane: plane)
    }

    static func processCharts(_ world: World, plane: CompositeVersion) {
        for chartObject in plane.filter(type: StockFlowDomain.Types.Chart) {
            guard let chartEntity = world.entity(chartObject.objectID)
            else { continue }
            let chartComponent = Chart(from: chartObject)
            chartEntity.setComponent(chartComponent)
        }
    }
    
    static func processSeries(_ world: World, plane: CompositeVersion) {

        for seriesEdge in plane.filter(type: StockFlowDomain.Types.ChartSeries) {
            guard let seriesEntity = world.entity(seriesEdge.objectID),
                  case .edge(let originID, let targetID) = seriesEdge.topology,
                  let targetObject = plane[targetID],
                  let targetEntity = world.entity(targetID),
                  let chartEntity = world.entity(originID)
            else { continue }

            // FIXME: Use bounds from series object first.
            let bounds = DisplayValueBounds(from: targetObject)
            let color: String? = targetObject["color"]
            let colorKey: AdaptableColorKey?
            colorKey = color.map { AdaptableColorKey(rawValue: $0) } ?? nil

            let series = ChartSeries(
                colorKey: colorKey,
                displayBounds: bounds
            )
            seriesEntity.setComponent(series)
            seriesEntity.relate(ChildOf(), to: chartEntity.runtimeID)
            seriesEntity.relate(RepresentationOf(), to: targetEntity.runtimeID)
        }
    }
}
