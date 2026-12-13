# *********************************************************************************
#=
# Example of an inputs dictionary into the multinode_create_plots function
    # REopt multinode can automatically create a dictionary like this after running the model
    
data_dictionary_for_plots = Dict([
    ("voltage_plot_time_step", 1),
    ("time_steps_for_results_dashboard", time_steps_for_results_dashboard ),
    ("Multinode_Inputs", Multinode_Inputs),
    ("outage_survival_results", outage_survival_results),
    ("outage_start_timesteps_checked", outage_start_timesteps),
    ("TimeStamp", TimeStamp),
    ("OutageLength_TimeSteps_Input", OutageLength_TimeSteps_Input),
    ("m_outagesimulator", m_outagesimulator),
    ("DataDictionaryForEachNode", DataDictionaryForEachNode),
    ("resilience_simulator_results_for_plotting", resilience_simulator_results_for_plotting),
    ("Compiled_results)
])
=#

using Plots, JuMP

function multinode_create_plots(data_dictionary_for_plots, filepath_for_saving_plots, time_steps_for_results_dashboard, data_eng; powerflowplot_arrowlength=0.01, plot_types="dynamic", plot_bus_labels=true, plot_phase_labels=true, static_plot_parameters=Dict())
    
    # Extract some information from the inputs dictionary
    Multinode_Inputs = data_dictionary_for_plots["Multinode_Inputs"]
    DataDictionaryForEachNode = data_dictionary_for_plots["DataDictionaryForEachNode"]
    TimeStamp = data_dictionary_for_plots["TimeStamp"]
    CompiledResults = data_dictionary_for_plots["CompiledResults"]

    
    # Create a folder for the results
    folder = filepath_for_saving_plots*"/plots_"*TimeStamp
    mkdir(folder)
    
    phases_for_each_line =  REopt.create_dictionary_of_phases_for_each_line(data_eng)  # Initiate this dictionary with just the phases for each line; 
    phases_for_each_line_and_transformer_line, lines, transformer_busses = REopt.add_transformer_lines_to_the_dictionary(data_eng, collect(keys(data_eng["line"])), phases_for_each_line) # Then add the line IDs and phases for each transformer, representing the transformers as lines
    all_lines_including_transformers_as_lines =  collect(keys(phases_for_each_line_and_transformer_line))
    
    if length(filepath_for_saving_plots) > 75
        @warn "The file path entered into the multinode_create_plots function is long and the code may error when trying to save the plots"
    end

    # Generate warnings or errors for improper inputs into the multinode plotting function
    if Multinode_Inputs.number_of_plots_from_resilience_simulator > Multinode_Inputs.number_of_resilience_events_to_simulate
        @warn("In the Multinode_Inputs dictionary, the number_of_plots_from_resilience_simulator is larger than the number_of_resilience_events_to_simulate, so fewer plots than indicated by number_of_plots_from_resilience_simulator will be generated.")
    end

    # If only using PMD (and not the simple powerflow model), then prevent trying to plot a REopt timestep that does not exist in the PMD model
    if !(Multinode_Inputs.apply_simple_power_balance_model_to_timesteps_that_do_not_use_PMD)
        for i in time_steps_for_results_dashboard
            if i ∉ Multinode_Inputs.PMD_time_steps
                throw(@error("Because the simple power balance model is not being used, please make this adjustment to the model inputs: every time step for the results dashboard (time_steps_for_results_dashboard) must be in the PMD time steps (PMD_time_steps)."))
            end
        end
    end

    if maximum(time_steps_for_results_dashboard) > Int(8760*Multinode_Inputs.time_steps_per_hour)
        throw(@error("The entries in the time_steps_for_results_dashboard array should not exceed the maximum number of timesteps"))
    elseif minimum(time_steps_for_results_dashboard) < 1
        throw(@error("The entries in the time_steps_for_results_dashboard array should not by less than 1"))
    end

    if data_dictionary_for_plots["voltage_plot_time_step"] > length(Multinode_Inputs.PMD_time_steps)
        throw(@error("In the Multinode_Inputs dictionary, the voltage_plot_time_step should be less than or equal to the number of timesteps in PMD_time_steps"))
    end
    
    # Plot resilience simulator results if the resilience simulator was run. The results are organized by resilience scenario, and then by the length of the resilience event
    if Multinode_Inputs.run_resilience_simulator
        mkdir(folder*"/Resilience_Simulation_Plots")

        for scenario_name in collect(keys(data_dictionary_for_plots["resilience_simulator_results_for_plotting"]))
            scenario_plot_data = data_dictionary_for_plots["resilience_simulator_results_for_plotting"][scenario_name]

            for y in collect(keys(scenario_plot_data))
                
                MapResilienceSimulatorResultsPlots(Multinode_Inputs, 
                                            data_dictionary_for_plots["outage_survival_results"][scenario_name][y], 
                                            data_dictionary_for_plots["outage_start_timesteps_checked"][scenario_name][y], 
                                            data_dictionary_for_plots["TimeStamp"], 
                                            y,
                                            folder,
                                            scenario_name)
                
                run_keys = collect(keys(scenario_plot_data[y]))
                run_values = filter(x-> x isa Int, run_keys)
                
                for z in run_values
                    data = scenario_plot_data[y][z]
                    print("\n making plots for $(scenario_name), $(y),$(z)")
                    m_resiliencesimulator = data["model"]
                    NodeList = data["NodeList"]
                    x = data["x"]
                    i = data["i"]
                    TotalTimeSteps = data["TotalTimeSteps"]
                    ResilienceEventLength_TimeSteps_Input = y
                    if termination_status(m_resiliencesimulator) == JuMP.OPTIMAL # double check that the resilience simulator solved
                        CreatePlotsForResilienceSimulatorModel(Multinode_Inputs, m_resiliencesimulator, DataDictionaryForEachNode, ResilienceEventLength_TimeSteps_Input, TimeStamp, TotalTimeSteps, NodeList, x, i, folder, scenario_name)
                    end
                end
            end
        end
    end
    
    # Create a voltage plot
    if Multinode_Inputs.number_of_phases == 1
        REoptPlots.Create_Voltage_Plot(CompiledResults, TimeStamp, data_dictionary_for_plots["voltage_plot_time_step"], folder)
    else
        REoptPlots.Create_Multiphase_Voltage_Plot(CompiledResults, TimeStamp, data_dictionary_for_plots["voltage_plot_time_step"], folder)
    end

    # Plot the power flows on a map, if bus coordinates were provided
    if Multinode_Inputs.bus_coordinates != ""
        PMD_line_info = data_eng["line"]
        lines_in_PMD = collect(keys(data_eng["line"])) # Vector of line names based on data in PMD (which doesn't represent the transformers as lines)  
        busses_in_PMD = collect(keys(data_eng["bus"]))
        
        REoptPlots.PlotPowerFlows(CompiledResults, TimeStamp, time_steps_for_results_dashboard, folder, all_lines_including_transformers_as_lines, lines_in_PMD, PMD_line_info, busses_in_PMD; plot_bus_labels=plot_bus_labels, plot_phase_labels=plot_phase_labels, powerflowplot_arrowlength=powerflowplot_arrowlength, plot_types=plot_types, static_plot_parameters=static_plot_parameters)

        REoptPlots.Aggregated_PowerFlows_Plot(CompiledResults, TimeStamp, Multinode_Inputs, data_dictionary_for_plots["REoptInputs_Combined"], data_dictionary_for_plots["substation_power_flow"], folder)

        REoptPlots.CreateResultsMap(CompiledResults, Multinode_Inputs, TimeStamp, folder, all_lines_including_transformers_as_lines, lines_in_PMD, PMD_line_info, busses_in_PMD; plot_bus_labels=plot_bus_labels, plot_phase_labels=plot_phase_labels, plot_types=plot_types, static_plot_parameters=static_plot_parameters)
  
    end
end


function CreateResultsMap(results, Multinode_Inputs, TimeStamp, folder, all_lines_including_transformers_as_lines, lines_in_PMD, PMD_line_info, busses_in_PMD; plot_bus_labels=true, plot_phase_labels=true, plot_types="dynamic+static", static_plot_parameters=Dict())

    bus_key_values, line_key_values, bus_cords, line_cords, busses = REopt.CollectMapInformation(results, Multinode_Inputs, all_lines_including_transformers_as_lines, lines_in_PMD, PMD_line_info, busses_in_PMD) 

    results_by_node = REopt.CollectResultsByNode(results, busses)

    # The percentage of the PMD time steps with a bus voltage violation, for the buses that have a violation (empty unless allow_bus_voltage_violations is true)
    bus_voltage_violation_percentages = BusVoltageViolationPercentages(results, Multinode_Inputs, bus_key_values)

    # The line flow violations (for the lines in line_key_values) and the transformer violations (grouped by the buses that the transformers connect), which are empty unless the violations are allowed in the model
    line_flow_violations = LineFlowViolationsForMap(results, Multinode_Inputs, line_key_values)
    transformer_violations = TransformerViolationsForMap(results, Multinode_Inputs, bus_cords)
    any_violation_type_allowed = Multinode_Inputs.allow_bus_voltage_violations || Multinode_Inputs.allow_line_flow_constraint_violations || Multinode_Inputs.allow_transformer_power_violation
    any_violations = !isempty(bus_voltage_violation_percentages) || !isempty(line_flow_violations) || !isempty(transformer_violations)

    if (plot_types == "dynamic") || (plot_types=="dynamic+static")

        traces = PlotlyJS.GenericTrace[] # initiate the vector as a vector of PlotlyJS traces

        # Split buses into "with tech" (PV/Battery/Generator sized) and "without tech", and the buses with a voltage violation (which are shown in red).
        # CollectResultsByNode returns "" for buses with no tech, otherwise a string starting with ": ".
        buses_with_violation = [b for b in bus_key_values if haskey(bus_voltage_violation_percentages, b)]
        buses_with_tech    = [b for b in bus_key_values if results_by_node[b] != "" && !haskey(bus_voltage_violation_percentages, b)]
        buses_without_tech = [b for b in bus_key_values if results_by_node[b] == "" && !haskey(bus_voltage_violation_percentages, b)]

        # Add traces for the lines.
        # Note: bus_cords / line_cords entries are stored as [Latitude, Longitude]
        # (see CollectMapInformation), so index [1] is lat (y) and index [2] is lon (x).
        for i in 1:length(line_key_values)
            trace_line = PlotlyJS.scatter(
                        x = [line_cords[line_key_values[i]][1][2], line_cords[line_key_values[i]][2][2]],
                        y = [line_cords[line_key_values[i]][1][1], line_cords[line_key_values[i]][2][1]],
                        mode = "lines",
                        hoverinfo = "none",
                        showlegend = false,
                        line = PlotlyJS.attr(color = "black", width = 2))
            push!(traces, trace_line)
        end

        # Start of section of code generated by AI
        # The indices of the traces that are hidden in the violation view (the buses without a violation)
        non_violation_bus_trace_indices = Int[]

        # Bus markers — no-tech buses (one trace, hover shows bus name)
        if !isempty(buses_without_tech)
            push!(traces, PlotlyJS.scatter(
                x = [bus_cords[b][2] for b in buses_without_tech],
                y = [bus_cords[b][1] for b in buses_without_tech],
                mode = "markers",
                marker = PlotlyJS.attr(size=8, color="blue"),
                text = buses_without_tech,
                hoverinfo = "text",
                showlegend = false,
                name = "Buses (no tech)"
            ))
            push!(non_violation_bus_trace_indices, length(traces))
        end

        # Bus markers — buses with tech (one trace, hover shows bus name + tech)
        if !isempty(buses_with_tech)
            push!(traces, PlotlyJS.scatter(
                x = [bus_cords[b][2] for b in buses_with_tech],
                y = [bus_cords[b][1] for b in buses_with_tech],
                mode = "markers",
                marker = PlotlyJS.attr(size=8, color="blue"),
                text = ["$(b)$(results_by_node[b])" for b in buses_with_tech],
                hoverinfo = "text",
                showlegend = false,
                name = "Buses (with tech)"
            ))
            push!(non_violation_bus_trace_indices, length(traces))
        end

        # Line flow violations — each line with a violation is a red line (hover shows the line name and the percentage of time steps with a violation).
        first_line_violation = true
        for line in sort(collect(keys(line_flow_violations)))
            # this for loop was generated with the assistance of AI
            r = line_flow_violations[line]
            x_start, x_end = line_cords[line][1][2], line_cords[line][2][2]
            y_start, y_end = line_cords[line][1][1], line_cords[line][2][1]
            hover_text = "Line: $(line)<br>Flow violation in $(round(r["percent_of_modeled_time_steps_with_violation"], digits=1))% of the modeled time steps<br>Maximum flow: $(r["maximum_flow_percent_of_rating"])% of the rating"
            push!(traces, PlotlyJS.scatter(
                x = [x_start, (x_start + x_end)/2, x_end],
                y = [y_start, (y_start + y_end)/2, y_end],
                mode = "lines+markers",
                line = PlotlyJS.attr(color = "red", width = 4),
                marker = PlotlyJS.attr(size = 10, color = "red", opacity = 0),
                text = fill(hover_text, 3),
                hoverinfo = "text",
                name = "Line flow violation",
                legendgroup = "line_flow_violation",
                showlegend = first_line_violation
            ))
            first_line_violation = false
        end

        # Transformer violations — one red filled triangle at the middle of the transformer (the transformers that connect the same buses share a triangle)
        if !isempty(transformer_violations)
            # this if statement was generated with the assistance of AI
            push!(traces, PlotlyJS.scatter(
                x = [v["x"] for v in values(transformer_violations)],
                y = [v["y"] for v in values(transformer_violations)],
                mode = "markers",
                marker = PlotlyJS.attr(size = 13, color = "red", symbol = "triangle-up"),
                text = [v["hover_text"] for v in values(transformer_violations)],
                hoverinfo = "text",
                name = "Transformer violation"
            ))
        end

        # Bus markers — buses with a voltage violation in at least one PMD time step (one trace, red, hover shows bus name, the percentage of time steps with a violation, and tech)
        if !isempty(buses_with_violation)
            # This if statement was generated by AI
            push!(traces, PlotlyJS.scatter(
                x = [bus_cords[b][2] for b in buses_with_violation],
                y = [bus_cords[b][1] for b in buses_with_violation],
                mode = "markers",
                marker = PlotlyJS.attr(size=10, color="red", symbol = "circle"),
                text = ["Bus: $(b)<br>Voltage violation in $(round(bus_voltage_violation_percentages[b], digits=1))% of the PMD time steps$(results_by_node[b] != "" ? "<br>" * results_by_node[b] : "")" for b in buses_with_violation],
                hoverinfo = "text",
                name = "Bus voltage violation"
            ))
        end

        # Build draggable annotation labels — separated so each group can be toggled independently.
        # Annotations are draggable with editable=true config (true point-and-drag, like PlotPowerFlows).
        # Buses with a voltage violation are labeled with the other buses (according to whether they have tech)
        buses_with_tech_for_labels    = [b for b in bus_key_values if results_by_node[b] != ""]
        buses_without_tech_for_labels = [b for b in bus_key_values if results_by_node[b] == ""]

        no_tech_labels = [PlotlyJS.attr(
                            x = bus_cords[b][2],
                            y = bus_cords[b][1],
                            text = b,
                            xanchor = "left",
                            yanchor = "bottom",
                            showarrow = true,
                            arrowhead = 0,
                            arrowwidth = 0.5,
                            font = PlotlyJS.attr(color = "black", size = 11)
                          ) for b in buses_without_tech_for_labels]

        with_tech_labels = [PlotlyJS.attr(
                              x = bus_cords[b][2],
                              y = bus_cords[b][1],
                              text = "$(b)$(results_by_node[b])",
                              xanchor = "left",
                              yanchor = "bottom",
                              showarrow = true,
                              arrowhead = 0,
                              arrowwidth = 0.5,
                              font = PlotlyJS.attr(color = "blue", size = 11)
                            ) for b in buses_with_tech_for_labels]

        annotations_all       = vcat(no_tech_labels, with_tech_labels)
        annotations_only_tech = with_tech_labels
        annotations_only_no_tech = no_tech_labels
        annotations_none      = []

        # Each button sets which traces are visible and which labels are shown. All of the traces are visible, except in the violation view
        # (which shows the lines and the violations (buses, lines, and transformers), without any of the labels)
        visible_all_traces = fill(true, length(traces))
        visible_only_violations = fill(true, length(traces))
        visible_only_violations[non_violation_bus_trace_indices] .= false
        annotations_no_violations_message = [PlotlyJS.attr(
                                                xref = "paper", yref = "paper", x = 0.5, y = 1.0, yanchor = "bottom",
                                                text = "No bus voltage, line flow, or transformer violations occurred in the modeled time steps", showarrow = false
                                              )]
        annotations_for_violation_view = !any_violations ? annotations_no_violations_message : annotations_none

        label_buttons = [
            PlotlyJS.attr(label = "Show all node labels",
                          method = "update",
                          args = [Dict("visible" => visible_all_traces), PlotlyJS.attr(annotations = annotations_all)]),
            PlotlyJS.attr(label = "Show only no-tech labels",
                          method = "update",
                          args = [Dict("visible" => visible_all_traces), PlotlyJS.attr(annotations = annotations_only_no_tech)]),
            PlotlyJS.attr(label = "Show only tech labels",
                          method = "update",
                          args = [Dict("visible" => visible_all_traces), PlotlyJS.attr(annotations = annotations_only_tech)]),
            PlotlyJS.attr(label = "Hide all node labels",
                          method = "update",
                          args = [Dict("visible" => visible_all_traces), PlotlyJS.attr(annotations = annotations_none)]),
        ]

        # The violation view button is only available if any of the violations (bus voltage, line flow, or transformer power) were allowed in the model
        if any_violation_type_allowed
            push!(label_buttons, PlotlyJS.attr(label = "Show parameter violations",
                                               method = "update",
                                               args = [Dict("visible" => visible_only_violations), PlotlyJS.attr(annotations = annotations_for_violation_view)]))
        end

        layout = PlotlyJS.Layout(
            title = "Multinode Results and Layout",
            showlegend = any_violations, # The legend identifies the red markers: bus voltage violations (circles), line flow violations (lines), and transformer violations (triangles)
            legend = PlotlyJS.attr(x = 1.02, xanchor = "left", y = 0.0, yanchor = "bottom", title = PlotlyJS.attr(text = "Violations")),
            editable = true,
            xaxis = PlotlyJS.attr(title = "Longitude", showgrid = true, zeroline = false, scaleanchor = "y", scaleratio = 1),
            yaxis = PlotlyJS.attr(title = "Latitude",  showgrid = true, zeroline = false),
            hovermode = "closest",
            annotations = annotations_all,
            updatemenus = [PlotlyJS.attr(
                type = "buttons",
                direction = "down",
                showactive = false,
                x = 1.02, xanchor = "left",
                y = 1.0,  yanchor = "top",
                buttons = label_buttons
            )]
        )

        config = PlotlyJS.PlotConfig(editable = true)
        # End of section of code generated by AI
        p = PlotlyJS.Plot(traces, layout; config = config)
        PlotlyJS.savefig(p, folder*"/Results_and_Layout.html")
    end
    

    if (plot_types == "static") || (plot_types=="dynamic+static")
        plot_size_guess = max(1200, (length(bus_key_values)*4))

        if !(isempty(static_plot_parameters))
            plot_size = "plot_size" in keys(static_plot_parameters) ? static_plot_parameters["plot_size"] : (plot_size_guess, plot_size_guess)
            plot_dpi = "plot_dpi" in keys(static_plot_parameters) ? static_plot_parameters["plot_dpi"] : 300
            xlimits_multiplier = "xlimits_multiplier" in keys(static_plot_parameters) ? static_plot_parameters["xlimits_multiplier"] : 0.3
            ylimits_multiplier = "ylimits_multiplier" in keys(static_plot_parameters) ? static_plot_parameters["ylimits_multiplier"] : 0.3
            font_size = "font_size" in keys(static_plot_parameters) ? static_plot_parameters["font_size"] : 6
            bus_marker_size = "bus_marker_size" in keys(static_plot_parameters) ? static_plot_parameters["bus_marker_size"] : 5
            line_width = "line_width" in keys(static_plot_parameters) ? static_plot_parameters["line_width"] : 2
        else
            plot_size = (plot_size_guess, plot_size_guess)
            plot_dpi = 300
            xlimits_multiplier = 0.3
            ylimits_multiplier = 0.3
            font_size = 6
            bus_marker_size = 5
            line_width = 2
        end

        print("\n The plot size is: $(plot_size)")

        # The legend (shown only if there are violations) identifies the red markers: bus voltage violations (circles), line flow violations (lines), and transformer violations (triangles)
        legend_setting = any_violations ? :outertopright : false

        for i in 1:length(line_key_values)
            y_vector = [line_cords[line_key_values[i]][1][1], line_cords[line_key_values[i]][2][1]]
            x_vector = [line_cords[line_key_values[i]][1][2], line_cords[line_key_values[i]][2][2]]
            if i == 1
                Plots.plot(x_vector, y_vector, lc="black", lw=line_width, label="")
            else
                Plots.plot!(x_vector, y_vector, lc="black", lw=line_width, label="")
            end
        end

        # Lines with a flow violation are drawn in red over the black lines
        first_line_violation = true
        for line in sort(collect(keys(line_flow_violations)))
            # This for statement was generated with the assistance of AI
            Plots.plot!([line_cords[line][1][2], line_cords[line][2][2]], [line_cords[line][1][1], line_cords[line][2][1]], lc="red", lw=2*line_width,
                        label = first_line_violation ? "Line flow violation" : "", legend=legend_setting)
            first_line_violation = false
        end
        
        #Plots.scatter([bus_cords[bus_key_values[1]][1]], [bus_cords[bus_key_values[1]][2]], mc="blue",ms=8, label= bus_key_values[1]*results_by_node[bus_key_values[1]] )
        first_bus_violation = true
        for i in 1:length(bus_key_values)
             # This for statement was generated with the assistance of AI
            bus_label = bus_key_values[i]*results_by_node[bus_key_values[i]]
            has_violation = haskey(bus_voltage_violation_percentages, bus_key_values[i])
            Plots.scatter!( [bus_cords[bus_key_values[i]][2]], [bus_cords[bus_key_values[i]][1]],
                            markercolor=has_violation ? :red : :blue, markerstrokewidth=0, markersize=bus_marker_size, 
                            label = (has_violation && first_bus_violation) ? "Bus voltage violation" : "",
                            axis=false, grid=false, legend=legend_setting, size=plot_size, dpi=plot_dpi, aspect_ratio=:equal)
            first_bus_violation = first_bus_violation && !has_violation
        end

        # Transformers with a violation are drawn as red triangles
        first_transformer_violation = true
        for v in values(transformer_violations)
             # This for statement was generated with the assistance of AI
            Plots.scatter!([v["x"]], [v["y"]], markercolor=:red, markershape=:utriangle, markerstrokewidth=0, markersize=1.6*bus_marker_size,
                           label = first_transformer_violation ? "Transformer violation" : "", legend=legend_setting)
            first_transformer_violation = false
        end

       
        # This section for the label placement was generated with the assistance of ChatGPT      
        placed_labels = Tuple{Float64, Float64, Float64, Float64}[]
        xmin, xmax = Plots.xlims()
        ymin, ymax = Plots.ylims()
        xscale = xmax - xmin
        yscale = ymax - ymin
        x_offset = 0.02 * xscale
        y_step = 0.02 * yscale
        for key in bus_key_values
            y, x = bus_cords[key]
            bus_label = string(key)*results_by_node[key]
            half_w, half_h = label_box(bus_label, xscale, yscale)
            x_label = x + x_offset + half_w
            y_label = y
            #=
            # vertical repositioning
            attempts = 0
            while test_overlaps(x_label, y_label, half_w, half_h, placed_labels) && (attempts < 50)
                y_label += y_step
                attempts += 1
            end
            push!(placed_labels, (x_label, y_label, half_w, half_h))
            moved = (y_label != y)
            # Draw an line only if the label was moved
            if moved
                x_end = x_label - half_w
                y_end = clamp(y, y_label - (0.25*half_h), y_label + (0.25*half_h))
                plot!([x, x_end], [y, y_end], lw=0.5, lc="black", legend=false)
            end
            =#
            Plots.annotate!(x_label, y_label, Plots.text(bus_label, :right, :bottom, font_size))
        end


        x_range = xmax - xmin
        y_range = ymax - ymin
        Plots.xlims!(xmin - (xlimits_multiplier * x_range), xmax + (xlimits_multiplier * x_range))
        Plots.ylims!(ymin - (ylimits_multiplier * y_range), ymax + (ylimits_multiplier * y_range))

        
        display(Plots.title!("Results and Layout"))

        Plots.savefig(folder*"/Results_and_Layout_StaticPlot.png")

    end
end


function calculate_max_and_min(line_cords, line_key_values)
        min_x = 0
        max_x = 0
        min_y = 0
        max_y = 0

        x_vector = [line_cords[line_key_values[1]][1][1], line_cords[line_key_values[1]][2][1]]
        y_vector = [line_cords[line_key_values[1]][1][2], line_cords[line_key_values[1]][2][2]]
   
        min_x = minimum(x_vector)
        max_x = maximum(x_vector)
        min_y = minimum(y_vector)
        max_y = maximum(y_vector)

        for i in 2:length(line_key_values)
            if maximum(x_vector) > max_x
                max_x = maximum(x_vector)
            end
            if minimum(x_vector) < min_x
                min_x = minimum(x_vector)
            end
            
            if maximum(y_vector) > max_y
                max_y = maximum(y_vector)
            end
            if minimum(y_vector) < min_y
                min_y = minimum(y_vector)
            end
            
        end

    return  min_x, max_x, min_y, max_y
end


function label_box(label, xscale, yscale)
    # This function was generated with the assistance of ChatGPT
    character_width = 0.012*xscale
    character_height = 0.035*yscale

    half_w = length(label) * character_width / 2
    half_h = character_height / 2

    return half_w, half_h
end


function test_overlaps(x, y, hw, hh, placed)
    # This function was generated with the assistance of ChatGPT
    any(abs(x-px) < (hw + phw) &&
        abs(y - py) < (hh + phh) 
        for (px, py, phw, phh) in placed)

end


function Create_Voltage_Plot(results, TimeStamp, voltage_plot_time_step, folder; file_suffix="")
    Multinode_Inputs = results["Multinode_Inputs"]
    # Generate list of lengths from the node to the substation
    DistancesToSourcebus, lengths_dict, paths_dict, paths, neighbors = REopt.DetermineDistanceFromSourcebus(Multinode_Inputs, results["PMD_data_eng"])

    # Determine the per unit voltage at each node
    timestep = voltage_plot_time_step
    
    per_unit_voltage = Dict([])
    for bus in keys(DistancesToSourcebus)
        if "w" in keys(results["PMD_results"]["nw"][string(timestep)]["bus"][bus])
            per_unit_voltage[bus] = sqrt(results["PMD_results"]["nw"][string(timestep)]["bus"][bus]["w"][1])
        elseif "Wr" in keys(results["PMD_results"]["nw"][string(timestep)]["bus"][bus])
            per_unit_voltage[bus] = sqrt(results["PMD_results"]["nw"][string(timestep)]["bus"][bus]["Wr"][1][1]) # TODO: figure out what "Wi" is in the results when using the SOCNLPUBFPowerModel formulation
        else
            throw(@error("Bus voltage results data is not available"))
        end
     end

    # Interactive plot using PlotlyJS
    traces = PlotlyJS.GenericTrace[]
    layout = PlotlyJS.Layout(title_text = "Voltage Stability, PMD Timestep $(timestep)", xaxis_title_text = "Distance from Substation", yaxis_title_text = "Per Unit Voltage")
    
    for line in keys(results["PMD_data_eng"]["line"])
        bus1 = results["PMD_data_eng"]["line"][line]["f_bus"]
        bus2 = results["PMD_data_eng"]["line"][line]["t_bus"]
        push!(traces, PlotlyJS.scatter(name = "Line $(line)", showlegend = false, fill = "none", line = PlotlyJS.attr(width = 1, color="black"),
                x = [DistancesToSourcebus[string(bus1)], DistancesToSourcebus[string(bus2)]],
                y = [per_unit_voltage[string(bus1)], per_unit_voltage[string(bus2)]]
            ))
    end

    for bus in keys(DistancesToSourcebus)
        voltage = round(per_unit_voltage[bus], digits = 6)
        push!(traces, PlotlyJS.scatter(name = "Node $(bus)", showlegend = false, text ="Node $(bus), p.u. voltage $(voltage)", hoverinfo = "text", fill = "none", line = PlotlyJS.attr(width = 3, color="black"),
                x = [DistancesToSourcebus[bus]],
                y = [per_unit_voltage[bus]]
            ))
    end       

    p = PlotlyJS.plot(traces, layout)
    PlotlyJS.savefig(p, folder*"/VoltagePlot_InteractivePlot"*file_suffix*".html")
    
    #display(p)
    
end


function Aggregated_PowerFlows_Plot(results, TimeStamp, Multinode_Inputs, REoptInputs_Combined, PowerFromGrid_data, folder)
    # Function to create additional plots using PlotlyJS
    

    NodeList = []
    for i in Multinode_Inputs.REopt_inputs_list
        push!(NodeList, i["Site"]["node"])
    end

    TotalLoad_series = zeros(Multinode_Inputs.time_steps_per_hour * 8760) # initiate the total load as 0
    for n in NodeList
        TotalLoad_series = TotalLoad_series + results["REopt_results"][n]["ElectricLoad"]["load_series_kw"] 
    end

    # determine all of the nodes with PV and determine total PV output across the entire network
    NodesWithPV = []
    for i in keys(results["REopt_results"])
        if "PV" in keys(results["REopt_results"][i])
            push!(NodesWithPV, i)
        end
    end
    
    # determine all of the nodes with Battery
    NodesWithBattery = []
    for i in keys(results["REopt_results"])
        if "ElectricStorage" in keys(results["REopt_results"][i])
            push!(NodesWithBattery, i)
        end
    end

    if Multinode_Inputs.display_information_during_modeling_run
        print("\n The nodes with PV are: ")
        print(NodesWithPV)
    end

    PVOutput = zeros(Multinode_Inputs.time_steps_per_hour * 8760)
    for NodeNumberTemp in NodesWithPV
        PVOutput = PVOutput + results["REopt_results"][NodeNumberTemp]["PV"]["electric_to_load_series_kw"] + results["REopt_results"][NodeNumberTemp]["PV"]["electric_to_grid_series_kw"]
        if NodeNumberTemp in NodesWithBattery
            if results["REopt_results"][NodeNumberTemp]["ElectricStorage"]["size_kw"] > 0
                PVOutput = PVOutput + results["REopt_results"][NodeNumberTemp]["PV"]["electric_to_storage_series_kw"]
            end
        end
    end

    BatteryOutput = zeros(Multinode_Inputs.time_steps_per_hour * 8760)
    BatteryCharging = zeros(Multinode_Inputs.time_steps_per_hour * 8760)
    for NodeNumberTemp in NodesWithBattery
        if results["REopt_results"][NodeNumberTemp]["ElectricStorage"]["size_kw"] > 0  # include this if statement to prevent trying to add in empty electric storage time series vectors
            BatteryOutput = BatteryOutput + results["REopt_results"][NodeNumberTemp]["ElectricStorage"]["storage_to_load_series_kw"] + results["REopt_results"][NodeNumberTemp]["ElectricStorage"]["storage_to_grid_series_kw"] 
            
            BatteryCharging = BatteryCharging + results["REopt_results"][NodeNumberTemp]["ElectricUtility"]["electric_to_storage_series_kw"]
            if "PV" in keys(results["REopt_results"][NodeNumberTemp])
                BatteryCharging = BatteryCharging + results["REopt_results"][NodeNumberTemp]["PV"]["electric_to_storage_series_kw"]
            end
            if "Generator" in keys(results["REopt_results"][NodeNumberTemp])
                BatteryCharging = BatteryCharging + results["REopt_results"][NodeNumberTemp]["Generator"]["electric_to_storage_series_kw"].data
            end
        end
    end

    # determine all of the nodes with generator
    NodesWithGenerator = []
    for i in keys(results["REopt_results"])
        if "Generator" in keys(results["REopt_results"][i])
            push!(NodesWithGenerator, i)
        end
    end
    GeneratorOutput = zeros(Multinode_Inputs.time_steps_per_hour * 8760)
    for NodeNumberTemp in NodesWithGenerator
        GeneratorOutput = GeneratorOutput + results["REopt_results"][NodeNumberTemp]["Generator"]["electric_to_load_series_kw"].data + results["REopt_results"][NodeNumberTemp]["Generator"]["electric_to_grid_series_kw"].data  # + results["REopt_results"][NodeNumberTemp]["Generator"]["electric_to_storage_series_kw"].data 
    end
    
    # Save the REopt Inputs for the site not to a variable
    FacilityMeterNode_REoptInputs = ""
    for p in REoptInputs_Combined
        if string(p.s.site.node) == p.s.settings.facilitymeter_node
            FacilityMeterNode_REoptInputs = p        
        end
    end
    
    # Save power input from the grid to a variable for plotting
    PowerFromGrid = zeros(Multinode_Inputs.time_steps_per_hour * 8760)
    if Multinode_Inputs.model_type == "PowerModelsDistribution"    
        PowerFromGrid = PowerFromGrid_data #"substation_power_flow" 
    end 
       
    #Plot the network-wide power use in a static plot
    #=
    days = collect(1:(Multinode_Inputs.time_steps_per_hour * 8760))/(Multinode_Inputs.time_steps_per_hour * 24)
    Plots.plot(days, TotalLoad_series, label="Total Load")
    Plots.plot!(days, PVOutput, label="Combined PV Output")
    Plots.plot!(days, BatteryOutput, label = "Combined Battery Output")
    Plots.plot!(days, BatteryCharging, label = "Combined Battery Charging")
    Plots.plot!(days, GeneratorOutput, label = "Combined Generator Output")
    Plots.plot!(days, PowerFromGrid, label = "Grid Power")
    if isempty(grid_outage_time_steps)
        Plots.xlims!(0,7*Multinode_Inputs.time_steps_per_hour) # Show the first week of results
    end
    # TODO: model the grid outages in the static plot

    Plots.title!("System Wide Power Demand and Generation")
    =#

    # Interactive plot using PlotlyJS
    traces = PlotlyJS.GenericTrace[]
    layout = PlotlyJS.Layout(title_text = "System Wide Power Demand and Generation", xaxis_title_text = "Day", yaxis_title_text = "Power (kW)")
    
    if Multinode_Inputs.model_type == "PowerModelsDistribution"
        
        max = 1.1 * maximum([maximum(TotalLoad_series), maximum(PVOutput), maximum(BatteryOutput), maximum(GeneratorOutput), maximum(PowerFromGrid)])
        min = 1.1 * minimum([minimum(TotalLoad_series), minimum(PVOutput), minimum(BatteryOutput), minimum(GeneratorOutput), minimum(PowerFromGrid)])

        # Group the PMD time steps into blocks of consecutive time steps; time steps are sorted first because the PMD_time_steps input is not necessarily in numerical order.
        PMD_TimeSteps_inREoptTime = sort(unique(collect(Iterators.flatten(Multinode_Inputs.PMD_time_steps))))

        start_values = []
        end_values = []

        for i in collect(1:length(PMD_TimeSteps_inREoptTime))
            if i == 1 || (PMD_TimeSteps_inREoptTime[i] - PMD_TimeSteps_inREoptTime[i-1] > 1)
                push!(start_values, PMD_TimeSteps_inREoptTime[i])
            end
            if i == length(PMD_TimeSteps_inREoptTime) || (PMD_TimeSteps_inREoptTime[i+1] - PMD_TimeSteps_inREoptTime[i] > 1)
                push!(end_values, PMD_TimeSteps_inREoptTime[i])
            end
        end

        for i in collect(1:length(start_values))
            start_temp = start_values[i] / (24* Multinode_Inputs.time_steps_per_hour)
            end_temp = end_values[i] / (24* Multinode_Inputs.time_steps_per_hour)
            
            if i == 1
                legend = true
            else
                legend = false
            end
            push!(traces, PlotlyJS.scatter(name = "PMD Timesteps", showlegend = legend, fill = "toself", 
                x = [start_temp,start_temp,end_temp,end_temp,start_temp],
                y = [min,max,max,min,min],
                mode = "lines",
                line = PlotlyJS.attr(width=0),
                fillcolor = "gray",
                opacity = 0.35
            ))
        end  
    end

    push!(traces, PlotlyJS.scatter(name = "Total load", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color="black", dash="dot"),
        x = days,
        y = TotalLoad_series
    ))
    push!(traces, PlotlyJS.scatter(name = "Combined PV Output", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color="green"),
        x = days,
        y = PVOutput
    ))
    push!(traces, PlotlyJS.scatter(name = "Combined Battery Output", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color="blue"),
        x = days,
        y = BatteryOutput
    ))
    push!(traces, PlotlyJS.scatter(name = "Combined Battery Charging", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color="rgb(37, 213, 255)"), # light blue
        x = days,
        y = -BatteryCharging
    ))
    push!(traces, PlotlyJS.scatter(name = "Combined Generator Output", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color="gray"),
        x = days,
        y = GeneratorOutput
    ))    
    push!(traces, PlotlyJS.scatter(name = "Power from Substation", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color="orange"),
        x = days,
        y = PowerFromGrid
    ))  
    
    #grid_outage_time_steps = REopt.GridOutageTimeStepsFromResilienceScenarios(Multinode_Inputs.resilience_scenarios) # The grid outages modeled in the optimization

    if !isempty(Multinode_Inputs.resilience_scenarios)
        
            colors = ["red", "brown", "teal","purple", "gold","darkslateblue","deeppink","magenta"]
            index = 1

        # The box extends above and below all of the plotted series, with a 10% margin
            # These box value calculations were written with the assistance of AI
        all_plotted_values = vcat(TotalLoad_series, PVOutput, BatteryOutput, -BatteryCharging, GeneratorOutput, PowerFromGrid)
        box_top = maximum(all_plotted_values)
        box_bottom = minimum(all_plotted_values)
        box_margin = 0.1 * max(abs(box_top), abs(box_bottom), 1.0)
        box_top += box_margin
        box_bottom -= box_margin

        for (index, (resilience_scenario_name, resilience_scenario)) in enumerate(Multinode_Inputs.resilience_scenarios)
            # This for loop was written with the assistance of AI

            # The time steps can be entered as nested vectors or ranges, so they are flattened first
            scenario_timesteps = REopt.FlattenTimeSteps(resilience_scenario["applicable_timesteps_in_optimization"])
            event_starts, event_ends = REopt.DetermineOutageStartsAndEnds(Multinode_Inputs, scenario_timesteps) # in days

            # One trace for all of the boxes of the scenario (the nothing values separate the boxes), so the scenario has a single legend entry
            box_x = Union{Nothing, Float64}[]
            box_y = Union{Nothing, Float64}[]
            for (event_start, event_end) in zip(event_starts, event_ends)
                append!(box_x, [event_start, event_start, event_end, event_end, event_start, nothing])
                append!(box_y, [box_bottom,  box_top,     box_top,   box_bottom, box_bottom, nothing])
            end

            push!(traces, PlotlyJS.scatter(name = "$(resilience_scenario_name)", showlegend = true, mode = "lines", fill = "none",
                line = PlotlyJS.attr(width = 3, color = colors[mod1(index, length(colors))]),
                x = box_x, y = box_y,
                hoverinfo = "name"))
        end

            #=
            # Original code
            for (resilience_scenario_name, resilience_scenario) in Multinode_Inputs.resilience_scenarios
                
                outage_starts, outage_ends = REopt.DetermineOutageStartsAndEnds(Multinode_Inputs, resilience_scenario["applicable_timesteps_in_optimization"])
                
                # Combine all of the outage start lines into one trace (and all of the end lines into one trace), so that each has a single legend entry that controls all of its lines.
                # The nothing values separate the lines so that they are not connected to each other.
                outage_line_y = [0, maximum(TotalLoad_series), nothing]

                if !isempty(outage_starts)
                    push!(traces, PlotlyJS.scatter(name = "$(resilience_scenario_name) Start", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color=colors[index]),
                        x = vcat([[i, i, nothing] for i in outage_starts]...),
                        y = repeat(outage_line_y, length(outage_starts))
                    ))
                end

                if !isempty(outage_ends)
                    push!(traces, PlotlyJS.scatter(name = "$(resilience_scenario_name) End", showlegend = true, fill = "none", line = PlotlyJS.attr(width = 3, color=colors[index], dash="dot"),
                        x = vcat([[i, i, nothing] for i in outage_ends]...),
                        y = repeat(outage_line_y, length(outage_ends))
                    ))
                end
            end
            =#
        
    end

    p = PlotlyJS.plot(traces, layout)
    PlotlyJS.savefig(p, folder*"/CombinedResults_PowerOutput_InteractivePlot.html")
    
end
 

function PlotPowerFlows(results, TimeStamp, REopt_timesteps_for_dashboard_InREoptTimes, folder, all_lines_including_transformers_as_lines, lines_in_PMD, PMD_line_info, busses_in_PMD; plot_bus_labels=true, plot_phase_labels=true, file_suffix="", powerflowplot_arrowlength=powerflowplot_arrowlength, plot_types="dynamic+static", static_plot_parameters=Dict())
    # This function plots the power flows through the network
    
    Multinode_Inputs = results["Multinode_Inputs"]
    bus_key_values, line_key_values, bus_cords, line_cords, busses, substation_cords = REopt.CollectMapInformation(results, Multinode_Inputs, all_lines_including_transformers_as_lines, lines_in_PMD, PMD_line_info, busses_in_PMD) 
    results_by_node = REopt.CollectResultsByNode(results, busses)

    Multinode_Inputs.display_information_during_modeling_run ? print("\n The substation coordinates are: $(substation_cords)") : nothing

    line_type = Dict()
    for line in all_lines_including_transformers_as_lines
        if line in lines_in_PMD
            line_type[line] = "solid" 
        else
            line_type[line] = "dash"
        end
    end
        
    # Determine the timesteps to plot based on the timesteps the user requested to plot in the dashboard
    maximum_timestep = maximum(REopt_timesteps_for_dashboard_InREoptTimes)
    minimum_timestep = minimum(REopt_timesteps_for_dashboard_InREoptTimes)
    PMDTimeSteps_InREoptTimes = Multinode_Inputs.PMD_time_steps
    timesteps = REopt_timesteps_for_dashboard_InREoptTimes   
    
    model_total_timesteps = Int(8760*Multinode_Inputs.time_steps_per_hour) 

    grid_outage_time_steps = REopt.GridOutageTimeStepsFromResilienceScenarios(Multinode_Inputs.resilience_scenarios) # The grid outages modeled in the optimization
    if !isempty(grid_outage_time_steps)
        PowerOutageIndicator = Array{String}(undef, model_total_timesteps)
        PowerOutageIndicator[:] .= "Not defined"
        for timestep in collect(1:model_total_timesteps) # REopt_timesteps_for_dashboard_InREoptTimes #PMDTimeSteps_for_dashboard_InPMDTimes
            if timestep in grid_outage_time_steps
                PowerOutageIndicator[timestep] = " Grid outage"
            else
                PowerOutageIndicator[timestep] = ""
            end
        end
    else
        PowerOutageIndicator = repeat([""], model_total_timesteps)
    end
    
    ResilienceScenarioIndicator = repeat([""], model_total_timesteps)
    if !isempty(Multinode_Inputs.resilience_scenarios)
        # This if statement was generated with the assistance of AI.
        for (resilience_scenario_name, resilience_scenario) in Multinode_Inputs.resilience_scenarios
            for scenario_timestep in REopt.FlattenTimeSteps(resilience_scenario["applicable_timesteps_in_optimization"])
                if 1 <= scenario_timestep <= model_total_timesteps
                    ResilienceScenarioIndicator[scenario_timestep] = ", Resilience scenario: $(resilience_scenario_name)"
                end
            end
        end
    end

    PowerFlowModelIndicator = Array{String}(undef, model_total_timesteps)
    PowerFlowModelIndicator[:] .= "Not defined"
    if Multinode_Inputs.apply_simple_power_balance_model_to_timesteps_that_do_not_use_PMD
        for timestep in collect(1:model_total_timesteps)
            if timestep in PMDTimeSteps_InREoptTimes
                PowerFlowModelIndicator[timestep] = "Model: PMD"
            else
                PowerFlowModelIndicator[timestep] = "Model: Simple Power Balance"
            end
        end
    else
        PowerFlowModelIndicator[:] .= "Model: PMD"
    end

    if Multinode_Inputs.display_information_during_modeling_run
        print("\n Timesteps for dashboard (in REopt times) are: ")
        print(timesteps)
    end

    # *******
    # The method in these asterisks came from ChatGPT
    color1 = [30,62,250] # blue
    color2 = [0,255,255] # cyan
    color3 = [255,255,0] # yellow
    color4 = [238,155,0] # orange
    color5 = [215,20,20] # red
    increments = 20 # steps must be a even number
    color1_to_color2 = [color1 .+ (color2 .- color1) * i / ((increments/4)-1) for i in 0:(Int(increments/4)-1) ]
    color2_to_color3 = [color2 .+ (color3 .- color2) * i / ((increments/4)-1) for i in 0:(Int(increments/4)-1) ]
    color3_to_color4 = [color3 .+ (color4 .- color3) * i / ((increments/4)-1) for i in 0:(Int(increments/4)-1) ]
    color4_to_color5 = [color4 .+ (color5 .- color4) * i / ((increments/4)-1) for i in 0:(Int(increments/4)-1) ]
    
    color_numbers = vcat(color1_to_color2, color2_to_color3, color3_to_color4, color4_to_color5)
    
    Colors = [string("rgb(",Int(round(c[1])),",",Int(round(c[2])),",",Int(round(c[3])),")") for c in color_numbers]
        
    deleteat!(Colors, increments) # with 20 increments, there should only be 19 color bins

    # Determine the maximum power in the data that is being plotted:
    powerflow = results["Dictionary_LineFlow_Power_Series"]
    max_power = 0
    power = 0
    for key in collect(keys(results["Dictionary_LineFlow_Power_Series"]))
        for i in timesteps
            p = results["Dictionary_LineFlow_Power_Series"][key]["ActiveLineFlow"][i]
            if typeof(p) != String
                power = abs(p)
                if power > max_power
                    max_power = power
                end
            end
        end
    end

    if max_power > 50
        Color_bins = round.(collect(range(0,(ceil(max_power/10)*10),increments)))
    elseif max_power < 10
        increments = Int(increments/2)
        Color_bins = round.(collect(range(0,max_power,increments)), digits=2)
    else
        increments = Int(increments/2)
        Color_bins = round.(collect(range(0,ceil(max_power),increments)), digits=2)
    end
    
    line_colors = Dict{Any, Any}()
    for line in line_key_values
        if !startswith(line, "xfmr_line")
            line_colors[line] = Vector{String}(undef, maximum(model_total_timesteps))
            line_colors[line][:] .= "rgb(1,1,1)" # default rgb(1,1,1), which indicates that data is not shown properly for that timestep
            for i in collect(1:model_total_timesteps) 
                for j in 1:(length(Color_bins)-1)
                    if typeof(powerflow[line]["ActiveLineFlow"][i]) != String
                        if abs(powerflow[line]["ActiveLineFlow"][i]) <= 0.001
                            line_colors[line][i] = "rgb(127, 137, 145)" # Grey line indicates no power flow
                        elseif (abs(powerflow[line]["ActiveLineFlow"][i]) >= Color_bins[j]) && (abs(powerflow[line]["ActiveLineFlow"][i]) <= Color_bins[j+1])
                            line_colors[line][i] = Colors[j]
                        end
                    end
                end
            end
        else
            # For transformers:
            line_colors[line] = Vector{String}(undef, maximum(model_total_timesteps))
            line_colors[line][:] .= "rgb(85,85,85)"
        end
    end
    
    x_bus_values = zeros(length(keys(bus_cords)))
    y_bus_values = zeros(length(keys(bus_cords)))

    for i in collect(1:length(keys(bus_cords)))
        x_bus_values[i] = bus_cords[collect(keys(bus_cords))[i]][2]
        y_bus_values[i] = bus_cords[collect(keys(bus_cords))[i]][1]
    end

    minx = minimum(x_bus_values)
    maxx = maximum(x_bus_values)
    miny = minimum(y_bus_values)
    maxy = maximum(y_bus_values)
    y0 = zeros(increments)
    y1 = zeros(increments)
    stepsize = (maxy - miny)/increments
    x_spacing = 0.05*(maxx - minx)
    legend_box_width = 0.02*(maxx - minx)
    x0 = maxx + x_spacing
    x1 = maxx + x_spacing + legend_box_width
    scaleratio_input = 0.85 # TODO: determine if this scale ratio should be different for different latitudes

    for i in collect(1:increments)
        y0[i] = miny + ((i-1)*stepsize)
        y1[i] = miny + (i * stepsize)
    end

    start_day = minimum_timestep/(24*Multinode_Inputs.time_steps_per_hour)
    end_day = maximum_timestep/(24*Multinode_Inputs.time_steps_per_hour)
    Symbol_data_inputs = SymbolData(results, line_cords, REopt_timesteps_for_dashboard_InREoptTimes, minx, maxx, scaleratio_input; powerflowplot_arrowlength = powerflowplot_arrowlength)

    start_datetime = Dates.format(DateTime(2021, 1, 1) + Day(floor(start_day)) + Second(round(60*60*24*(start_day - floor(start_day)))), "U d at HH:MM") # This line of code is based off of code suggested by generative AI
    end_datetime = Dates.format(DateTime(2021, 1, 1) + Day(floor(end_day)) + Second(round(60*60*24*(end_day - floor(end_day)))), "U d at HH:MM") # This line of code is based off of code suggested by generative AI

    if (Multinode_Inputs.number_of_phases == 1) || (plot_phase_labels == false)
        phase_labels = []
    elseif (Multinode_Inputs.number_of_phases == 2) || (Multinode_Inputs.number_of_phases == 3)
        phases_for_each_line = REopt.create_dictionary_of_phases_for_each_line(results["PMD_data_eng"])
        phases_for_each_line_and_transformer_line, lines, transformer_busses = REopt.add_transformer_lines_to_the_dictionary(results["PMD_data_eng"], collect(keys(results["PMD_data_eng"]["line"])), phases_for_each_line) # Then add the line IDs and phases for each transformer, representing the transformers as lines
        phase_information = phases_for_each_line_and_transformer_line

        print("\n Phase information is: $(phase_information)")
        phase_labels = [PlotlyJS.attr(xref='x', yref='y', xanchor="left", yanchor="bottom",
                                          x= Symbol_data_inputs[line_key_values[k]][1][1], 
                                          y= Symbol_data_inputs[line_key_values[k]][1][2],
                                          text = "Ø"*string(phase_information[line_key_values[k]]),
                                          font = PlotlyJS.attr(color="black", size = 6),
                                          showarrow=false
                                ) for k in 1:length(line_cords)]
    else
        throw(@error("The number of phases defined in the multi-node inputs dictionary is invalid."))
    end
    
    # Convert all of the characters to lower case
    line_cords = Dict(lowercase(String(key)) => value for (key,value) in line_cords)
    bus_cords = Dict(lowercase(String(key)) => value for (key,value) in bus_cords)
    

    if (plot_types == "dynamic") || (plot_types=="dynamic+static")
        
        if plot_bus_labels != false
            bus_labels = [PlotlyJS.attr(x=bus_cords[bus_cord_key][2], y=bus_cords[bus_cord_key][1], text=bus_cord_key*results_by_node[bus_cord_key], xanchor="right", yanchor="bottom", showarrow=true) for bus_cord_key in collect(keys(bus_cords))]
        else
            bus_labels = []
        end

        annotations_baseline = []
        annotations_baseline_with_bus_and_phase_labels = vcat(phase_labels, bus_labels)
        
        # Define the unchanging annotations as scatter plot data point labels to avoid issues with having annotations defined in each frame and in the overall plot layout
        frames = PlotlyJS.PlotlyFrame[ PlotlyJS.frame(             
                data = vcat([PlotlyJS.scatter(x=[line_cords[line_key_values[i]][1][2], line_cords[line_key_values[i]][2][2]], y=[line_cords[line_key_values[i]][1][1], line_cords[line_key_values[i]][2][1]], mode="lines+markers",marker=PlotlyJS.attr(color="black"), line=PlotlyJS.attr(width=3, color = line_colors[line_key_values[i]][j])) for i in collect(1:length(line_cords))],
                            [PlotlyJS.scatter(x=[x1],y=[y0[1] - stepsize],text=" 0 kW", mode="text", textposition="middle right")], 
                            [PlotlyJS.scatter(x=[x1],y=[y0[i]], text=" "*string(Color_bins[i])*" kW", mode="text", textposition="middle right") for i in collect(1:increments)],
                            [PlotlyJS.scatter(x=[x1],y=[y1[increments]],text="Power (kW)", mode="text", textposition="middle right")],
                            [PlotlyJS.scatter(x=[substation_cords[2]], y=[substation_cords[1]], text=PowerOutageIndicator[j], mode="text", textposition="middle right")],
                            [PlotlyJS.scatter(x=[x1], y=[y1[increments]+stepsize+(stepsize/2)], text=PowerFlowModelIndicator[j], mode="text", textposition="middle right")]
                           ),

                name = "time=$(j)",
                layout=PlotlyJS.attr(title_text="Power Flow Time Series Animation, from  $(start_datetime)  to  $(end_datetime)$(ResilienceScenarioIndicator[j])", 
                                    xaxis_title_text = "",
                                    yaxis_title_text = "",
                                                    
                                    shapes = vcat([PlotlyJS.line(xref='x', yref='y', 
                                                            x0= Symbol_data_inputs[line_key_values[k]][1][1], 
                                                            y0= Symbol_data_inputs[line_key_values[k]][1][2], 
                                                            x1= Symbol_data_inputs[line_key_values[k]][3][j], 
                                                            y1= Symbol_data_inputs[line_key_values[k]][4][j], 
                                                            line = PlotlyJS.attr(color=line_colors[line_key_values[k]][j]), 
                                                            ) for k in 1:length(line_cords)],
                                                    [PlotlyJS.line(xref='x', yref='y', 
                                                            x0= Symbol_data_inputs[line_key_values[k]][1][1], 
                                                            y0= Symbol_data_inputs[line_key_values[k]][1][2], 
                                                            x1= Symbol_data_inputs[line_key_values[k]][5][j], 
                                                            y1= Symbol_data_inputs[line_key_values[k]][6][j], 
                                                            line = PlotlyJS.attr(color=line_colors[line_key_values[k]][j]), 
                                                            ) for k in 1:length(line_cords)],
                                                [PlotlyJS.rect(x0=x0, y0= y0[i], x1=x1, y1=y1[i], fillcolor=Colors[i], line=PlotlyJS.attr(width=0), xref='x',yref='y') for i in collect(1:(increments-1))],
                                                [PlotlyJS.rect(x0=x0, y0= y0[1] - stepsize - (stepsize/2), x1=x1, y1=y1[1] - stepsize - (stepsize/2), fillcolor="rgb(127, 137, 145)", line=PlotlyJS.attr(width=0), xref='x',yref='y')]
                                                )
                                    )) for j in timesteps]
        
        steps_days = [Dates.format(DateTime(2021, 1, 1) + Day(floor(day)) + Second(round(60*60*24*(day - floor(day)))), "U d at HH:MM") for day in (collect(1:model_total_timesteps)/(24*Multinode_Inputs.time_steps_per_hour))]# This line of code is based off of code suggested by generative AI
        
        steps = [PlotlyJS.attr(method = "animate",
                args = [["time=$(i)"], PlotlyJS.attr(frame=PlotlyJS.attr(duration=500, redraw=true), mode="immediate", transition=PlotlyJS.attr(duration=0))],
                label = steps_days[i]*" (ts=$(i))") for i in timesteps]
        layout = PlotlyJS.Layout(
            showlegend=false,
            editable=true,
            xaxis = PlotlyJS.attr(showticklabels=false, scaleanchor='y', scaleratio = scaleratio_input),
            yaxis = PlotlyJS.attr(showticklabels=false, scaleanchor='x'),
            annotations = annotations_baseline_with_bus_and_phase_labels,           
            sliders=[PlotlyJS.attr(yanchor="top", 
                        xanchor="left",
                        currentvalue=PlotlyJS.attr(prefix="Day: ", visible=true, font_size=12),
                        steps=steps,
                        active=0,
                        minorticklen=0
                        )],
            updatemenus = [PlotlyJS.attr(
                type="buttons",
                showactive=false,
                buttons=[
                    PlotlyJS.attr(
                        label="Animate", method="animate",
                        args=[nothing,PlotlyJS.attr(transition=PlotlyJS.attr(duration=0),fromcurrent=true, visible=true, frame=PlotlyJS.attr(duration=500, redraw=true), mode="immediate")]),
                    PlotlyJS.attr(
                        label="Pause", method="animate",
                        args=[[nothing],PlotlyJS.attr(transition=PlotlyJS.attr(duration=0), mode="immediate")]),
                    PlotlyJS.attr(
                        label = "Show bus, results, and phase labels",
                        method = "relayout",
                        args=[PlotlyJS.attr(annotations=annotations_baseline_with_bus_and_phase_labels)]
                    ),
                    PlotlyJS.attr(
                        label = "Hide bus, results, and phase labels",
                        method = "relayout",
                        args=[PlotlyJS.attr(annotations=annotations_baseline)]
                    )
                    ])])
        
        data = vcat([PlotlyJS.scatter(x=[line_cords[line_key_values[i]][1][2], line_cords[line_key_values[i]][2][2]], y=[line_cords[line_key_values[i]][1][1], line_cords[line_key_values[i]][2][1]], line=PlotlyJS.attr(width=3, color = line_colors[line_key_values[i]][timesteps[1]], dash=line_type[line_key_values[i]])) for i in 1:length(line_cords)],
                    [PlotlyJS.scatter(x=[x1],y=[y0[1] - stepsize],text=" 0 kW", mode="text", textposition="middle right")], 
                    [PlotlyJS.scatter(x=[x1],y=[y0[i]], text=" "*string(Color_bins[i])*" kW", mode="text", textposition="middle right") for i in collect(1:increments)],
                    [PlotlyJS.scatter(x=[x1],y=[y1[increments]],text="Power (kW)", mode="text", textposition="middle right")],
                    [PlotlyJS.scatter(x=[substation_cords[2]], y=[substation_cords[1]], text=PowerOutageIndicator[timesteps[1]], mode="text", textposition="middle right")],
                    [PlotlyJS.scatter(x=[x1], y=[y1[increments]+stepsize+(stepsize/2)], text=PowerFlowModelIndicator[timesteps[1]], mode="text", textposition="middle right")]
                    )

        config= PlotlyJS.PlotConfig(editable=true)
        p = PlotlyJS.Plot(data, layout, frames; config=config)
        PlotlyJS.savefig(p, folder*"/PowerFlowAnimation"*file_suffix*".html")       
    end

    if (plot_types == "static") || (plot_types=="dynamic+static")

        mkdir(folder*"/Static_powerflow_plots_per_timestep")

        for j in timesteps
            timestep_day = j/(24*Multinode_Inputs.time_steps_per_hour)
            
            plot_size_guess = max(1200, (length(bus_key_values)*4))
            
            if !(isempty(static_plot_parameters))
                plot_size = "plot_size" in keys(static_plot_parameters) ? static_plot_parameters["plot_size"] : (plot_size_guess, plot_size_guess)
                plot_dpi = "plot_dpi" in keys(static_plot_parameters) ? static_plot_parameters["plot_dpi"] : 300
                xlimits_multiplier = "xlimits_multiplier" in keys(static_plot_parameters) ? static_plot_parameters["xlimits_multiplier"] : 0.3
                ylimits_multiplier = "ylimits_multiplier" in keys(static_plot_parameters) ? static_plot_parameters["ylimits_multiplier"] : 0.3
                font_size = "font_size" in keys(static_plot_parameters) ? static_plot_parameters["font_size"] : 6
                bus_marker_size = "bus_marker_size" in keys(static_plot_parameters) ? static_plot_parameters["bus_marker_size"] : 5
                line_width = "line_width" in keys(static_plot_parameters) ? static_plot_parameters["line_width"] : 2
            else
                plot_size = (plot_size_guess, plot_size_guess)
                plot_dpi = 300
                xlimits_multiplier = 0.3
                ylimits_multiplier = 0.3
                font_size = 6
                bus_marker_size = 5
                line_width = 2
            end

            for i in 1:length(line_key_values)
                y_vector = [line_cords[line_key_values[i]][1][1], line_cords[line_key_values[i]][2][1]]
                x_vector = [line_cords[line_key_values[i]][1][2], line_cords[line_key_values[i]][2][2]]
                if i == 1
                    Plots.plot(x_vector, y_vector, lc=line_colors[line_key_values[i]][j], lw=line_width)
                else
                    Plots.plot!(x_vector, y_vector, lc=line_colors[line_key_values[i]][j], lw=line_width)
                end
            end
            
            if plot_bus_labels != false
                for i in 1:length(bus_key_values)
                    bus_label = bus_key_values[i]*results_by_node[bus_key_values[i]]
                    Plots.scatter!([bus_cords[bus_key_values[i]][2]], [bus_cords[bus_key_values[i]][1]],
                                    markercolor=:blue, markerstrokewidth=0, markersize=bus_marker_size, 
                                    axis=false, grid=false, legend=false, size=plot_size, dpi=plot_dpi, aspect_ratio=:equal)
                end
            end

            # This section for the label placement was generated with the assistance of ChatGPT      
            placed_labels = Tuple{Float64, Float64, Float64, Float64}[]
            xmin, xmax = Plots.xlims()
            ymin, ymax = Plots.ylims()
            xscale = xmax - xmin
            yscale = ymax - ymin
            x_offset = 0.02 * xscale
            y_step = 0.02 * yscale
            for key in bus_key_values
                y, x = bus_cords[key]
                bus_label = string(key)*results_by_node[key]
                #half_w, half_h = label_box(bus_label, xscale, yscale)
                x_label = x  #+ x_offset + half_w
                y_label = y
                #=
                # vertical repositioning
                attempts = 0
                while test_overlaps(x_label, y_label, half_w, half_h, placed_labels) && (attempts < 5)
                    y_label += y_step
                    attempts += 1
                end
                push!(placed_labels, (x_label, y_label, half_w, half_h))
                moved = (y_label != y)
                # Draw an line only if the label was moved
                if moved
                    x_end = x_label - half_w
                    y_end = clamp(y, y_label - (0.25*half_h), y_label + (0.25*half_h))
                    plot!([x, x_end], [y, y_end], lw=0.5, lc="black", legend=false)
                end
                =#
                Plots.annotate!(x_label, y_label, Plots.text(bus_label, :right, :bottom, font_size))
            end

            for i in collect(1:increments)
                Plots.annotate!(x1, y0[i], Plots.text(" "*string(Color_bins[i])*" kW"; halign = :left, valign = :center))
            end
            Plots.annotate!(x1,y0[1] - stepsize, Plots.text(" 0 kW"; halign = :left, valign = :center))
            Plots.annotate!(x1,y1[increments], Plots.text("Power (kW)"; halign = :center, valign = :top))
            Plots.annotate!(substation_cords[2], substation_cords[1], Plots.text(PowerOutageIndicator[j],  :right, :top))
            Plots.annotate!(x1, y1[increments]+stepsize+(stepsize/2), Plots.text(PowerFlowModelIndicator[j], :right, :bottom))
                        
            # Add phase labels:
            if plot_phase_labels != false
                for k in 1:length(line_cords)
                    Plots.annotate!(Symbol_data_inputs[line_key_values[k]][1][1], Symbol_data_inputs[line_key_values[k]][1][2],
                                                Plots.text("Ø"*string(phase_information[line_key_values[k]]), :left, :bottom, 4))
                end
            end
            
            # Plot one half of the arrow
            for k in 1:length(line_cords)
                Plots.plot!([Symbol_data_inputs[line_key_values[k]][1][1], Symbol_data_inputs[line_key_values[k]][3][j]], 
                            [Symbol_data_inputs[line_key_values[k]][1][2], Symbol_data_inputs[line_key_values[k]][4][j]], 
                            lc=line_colors[line_key_values[k]][j], lw=line_width)
            end

            # Plot the other half of the arrow
            for k in 1:length(line_cords)
                Plots.plot!([Symbol_data_inputs[line_key_values[k]][1][1], Symbol_data_inputs[line_key_values[k]][5][j]], 
                            [Symbol_data_inputs[line_key_values[k]][1][2], Symbol_data_inputs[line_key_values[k]][6][j]], 
                            lc=line_colors[line_key_values[k]][j], lw=line_width)
            end

            # Plot the legend
            for i in collect(1:(increments-1))
                Plots.plot!(Plots.Shape([x0, x0, x1, x1],[y0[i], y1[i], y1[i], y0[i]]), color=Colors[i], lw=0)
            end

            grey_box_y_value_0 = y0[1] - stepsize - (stepsize/2)
            grey_box_y_value_1 = y1[1] - stepsize - (stepsize/2)
            
            Plots.plot!(Plots.Shape([x0, x0, x1, x1],[grey_box_y_value_0, grey_box_y_value_1, grey_box_y_value_1, grey_box_y_value_0]), color="rgb(127, 137, 145)", lw=0)
                                
            x_range = xmax - xmin
            y_range = ymax - ymin
            Plots.xlims!(xmin - (xlimits_multiplier * x_range), xmax + (xlimits_multiplier * x_range))
            Plots.ylims!(ymin - (ylimits_multiplier * y_range), ymax + (ylimits_multiplier * y_range))

            label_datetime = Dates.format(DateTime(2021, 1, 1) + Day(floor(timestep_day)) + Second(round(60*60*24*(timestep_day - floor(timestep_day)))), "U d at HH:MM") # This line of code is based off of code suggested by generative AI
            display(Plots.title!("Powerflow Results and Layout: $(label_datetime) (time step $(j))$(ResilienceScenarioIndicator[j])"))

            Plots.savefig(folder*"/Static_powerflow_plots_per_timestep/Powerflow_Results_and_Layout_StaticPlot_timestep$(j).png")
           
        end

        frames = "N/A"
        layout= "N/A"
        steps="N/A"
        data="N/A"
    end
 
    return frames, layout, steps, line_cords, bus_cords, data,  bus_key_values, line_key_values, line_colors, timesteps, powerflow, Symbol_data_inputs
end


function SymbolData(results, line_cords, timesteps_to_model, minx, maxx, scaleratio_input; powerflowplot_arrowlength=0.01)
    # Function to generate information for mapping a power flow direction symbol in the power flow chart
    SymbolDictionary = Dict()
    powerflow = results["Dictionary_LineFlow_Power_Series"]
    
    for i in collect(keys(line_cords))
        if !(startswith(i, "xfmr_line"))
            midpoint = [0,0]
            x_average = 0.5 * (line_cords[i][1][2] + line_cords[i][2][2])
            y_average = 0.5 * (line_cords[i][1][1] + line_cords[i][2][1])
            midpoint = [x_average, y_average]
            
            x_change = line_cords[i][2][2] - line_cords[i][1][2]
            y_change = line_cords[i][2][1] - line_cords[i][1][1]
            if x_change != 0
                slope_radians = atan(y_change, x_change)
            elseif y_change > 0
                slope_radians = 3.14159 / 2
            elseif y_change < 0
                slope_radians = -3.14159 / 2
            else
                # For the situation where x_change and y_change are zero
                print("\n For $(i), the x_change is: $(x_change), and y_change is: $(y_change); may need to update the code for slope_radians for proper plotting")
                slope_radians = 3.14159 / 2
            end
            slope_degrees = slope_radians * (180 / 3.14159)
            SymbolDictionary[i] = [midpoint, slope_degrees, [], [], [], []] # initiate the arrays for the end points of the arrows
            arrow_angle_radians = pi / 4 
            arrow_length = powerflowplot_arrowlength * (maxx - minx) # define the arrow length as a multiplier of the plot size
            x2 = zeros(maximum(timesteps_to_model))
            y2 = zeros(maximum(timesteps_to_model))
            x3 = zeros(maximum(timesteps_to_model))
            y3 = zeros(maximum(timesteps_to_model))

            for j in timesteps_to_model
                active_power = powerflow[i]["ActiveLineFlow"][j]

                if active_power < -0.001
                    x2[j] = midpoint[1] + (arrow_length * cos(slope_radians + arrow_angle_radians))
                    y2[j] = midpoint[2] + (arrow_length * sin(slope_radians + arrow_angle_radians) * scaleratio_input)

                    x3[j] = midpoint[1] + (arrow_length * cos(slope_radians - arrow_angle_radians))
                    y3[j] = midpoint[2] + (arrow_length * sin(slope_radians - arrow_angle_radians) * scaleratio_input)
                
                elseif active_power > 0.001
                    x2[j] = midpoint[1] - (arrow_length * cos(slope_radians + arrow_angle_radians))
                    y2[j] = midpoint[2] - (arrow_length * sin(slope_radians + arrow_angle_radians) * scaleratio_input)

                    x3[j] = midpoint[1] - (arrow_length * cos(slope_radians - arrow_angle_radians))
                    y3[j] = midpoint[2] - (arrow_length * sin(slope_radians - arrow_angle_radians) * scaleratio_input)
                
                else
                    # If there is no power flow in the line, draw the angled line to start and stop at the midpoint (so no arrow will be shown)
                    x2[j] = midpoint[1]
                    y2[j] = midpoint[2]
                    x3[j] = midpoint[1]
                    y3[j] = midpoint[2]
                end
            end

            SymbolDictionary[i][3] = x2
            SymbolDictionary[i][4] = y2
            SymbolDictionary[i][5] = x3
            SymbolDictionary[i][6] = y3
        else
            midpoint = [0,0]
            x_average = 0.5 * (line_cords[i][1][2] + line_cords[i][2][2])
            y_average = 0.5 * (line_cords[i][1][1] + line_cords[i][2][1])
            midpoint = [x_average, y_average]
            slope_degrees = 0

            SymbolDictionary[i] = [midpoint, 
                                    slope_degrees, 
                                    fill(x_average, maximum(timesteps_to_model)), 
                                    fill(y_average, maximum(timesteps_to_model)), 
                                    fill(x_average, maximum(timesteps_to_model)), 
                                    fill(y_average, maximum(timesteps_to_model))]

        end       
    end

    return  SymbolDictionary
end


function CreatePlotsForResilienceSimulatorModel(Multinode_Inputs, m_resiliencesimulator, DataDictionaryForEachNode, ResilienceEventLength_TimeSteps_Input, TimeStamp, TotalTimeSteps, NodeList, x, i, folder, scenario_name)
    # This function makes plots for each of the REopt nodes, for one run of the resilience simulator for a resilience scenario
    
    plot_folder = folder*"/Resilience_Simulation_Plots/$(scenario_name)/ResilienceEventTimeStepsLength_$(ResilienceEventLength_TimeSteps_Input)_Simulation_Run_$(x)"
    mkpath(plot_folder)
    
    for n in NodeList
        Plots.plot(JuMP.value.(m_resiliencesimulator[Symbol("dvPVToLoad_"*n)]), label = "PV to Load", linewidth = 3)
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvGenToLoad_"*n)]), label = "Gen to Load", linewidth = 3)
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvBatToLoad_"*n)]), label = "Battery to Load", linewidth = 3)
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvBatToLoadWithEfficiency_"*n)]), label = "Battery to Load with Efficiency Loss", linewidth = 3)
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvGridToLoad_"*n)]), label = "Grid to Load", linewidth = 3)
        Plots.plot!(DataDictionaryForEachNode[n]["loads_kw"][i:(i+ResilienceEventLength_TimeSteps_Input-1)], label = "Total Load", linecolor = (:black), line = (:dash), linewidth = 3)
        Plots.xlabel!("Time Step") 
        Plots.ylabel!("Power (kW)") 
        Plots.title!("Node "*n*": Load Balance, resilience event timestep: "*string(i)*" of "*string(TotalTimeSteps))
        Plots.ylabel!("Power (kW)")
        Plots.savefig(plot_folder*"/Node_$(n)_Timestep_$(i)_Load_Balance_"*TimeStamp*".png")
    end 

    # Plots results for each node during the resilience event
    for n in NodeList
        # Plot the power export
        Plots.plot(JuMP.value.(m_resiliencesimulator[Symbol("dvPVToGrid_"*n)]), label = "PV to Grid")
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvGenToGrid_"*n)]), label = "Gen to Grid")
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvBatToGrid_"*n)]), label = "Battery to Grid")
        Plots.xlabel!("Time Step")
        Plots.ylabel!("Power (kW)")
        Plots.title!("Node "*n*": Power Export, resilience event timestep "*string(i)*" of "*string(TotalTimeSteps))
        Plots.ylabel!("Power (kW)")
        
        Plots.savefig(plot_folder*"/Node_$(n)_Timestep_$(i)_Power_Export_"*TimeStamp*".png")
    
        # Plot the battery flows
        Plots.plot(-JuMP.value.(m_resiliencesimulator[Symbol("dvBatToLoad_"*n)]), label = "Battery to Load")
        Plots.plot!(-JuMP.value.(m_resiliencesimulator[Symbol("dvBatToGrid_"*n)]), label = "Battery to Grid")
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvGridToBat_"*n)]), label = "Grid to Battery")
        Plots.plot!(JuMP.value.(m_resiliencesimulator[Symbol("dvPVToBat_"*n)]), label = "PV to Battery")
        Plots.xlabel!("Time Step")
        Plots.ylabel!("Power (kW)")
        Plots.title!("Node "*n*": Battery Flows, resilience event "*string(i)*" of "*string(TotalTimeSteps))
        
            Plots.ylabel!("Power (kW)")
       
        Plots.savefig(plot_folder*"/Node_$(n)_Timestep_$(i)_Battery_Flows_"*TimeStamp*".png")
    
        # Plot the battery charge:
        Plots.plot(JuMP.value.(m_resiliencesimulator[Symbol("BatteryCharge_"*n)]), label = "Battery Charge")
        Plots.xlabel!("Time Step")
        Plots.ylabel!("Charge (kWh)")
        Plots.title!("Node "*n*": Battery Charge, resilience event "*string(i)*" of "*string(TotalTimeSteps))
        
           Plots.ylabel!("Power (kW)")
        
        Plots.savefig(plot_folder*"/Node_$(n)_Timestep_$(i)_Battery_Charge_"*TimeStamp*".png")
    end
end


function MapResilienceSimulatorResultsPlots(Multinode_Inputs, resilience_survival_results, resilience_start_timesteps, TimeStamp, ResilienceEventLength_TimeSteps_Input, folder, scenario_name)
    # This function creates plots to summarize the resilience simulation results for one resilience scenario and one length of resilience event
    
    plot_folder = folder*"/Resilience_Simulation_Plots/$(scenario_name)"
    mkpath(plot_folder)

    indices_resilience_survived = findall(x -> x==1, resilience_survival_results) # Find indices of survived resilience events
    indices_resilience_not_survived = findall(x -> x==0, resilience_survival_results) # Find indices of non-survived resilience events

    print("\n the indices_resilience_survived is: $(indices_resilience_survived)")
    print("\n the resilience_survival_results are: $(resilience_survival_results)")
    resilience_start_timesteps_survived = resilience_start_timesteps[indices_resilience_survived]
    resilience_start_timesteps_not_survived = resilience_start_timesteps[indices_resilience_not_survived]

    time_of_day_survived = zeros(length(resilience_start_timesteps_survived))
    day_of_year_survived = zeros(length(resilience_start_timesteps_survived))
    time_of_day_not_survived = zeros(length(resilience_start_timesteps_not_survived))
    day_of_year_not_survived = zeros(length(resilience_start_timesteps_not_survived))

    for x in collect(1:length(resilience_start_timesteps_survived))
        time_of_day_survived[x] = resilience_start_timesteps_survived[x] % (24*Multinode_Inputs.time_steps_per_hour)
        day_of_year_survived[x] = ceil(resilience_start_timesteps_survived[x] / (24*Multinode_Inputs.time_steps_per_hour))
    end

    for x in collect(1:length(resilience_start_timesteps_not_survived))
        time_of_day_not_survived[x] = resilience_start_timesteps_not_survived[x] % (24*Multinode_Inputs.time_steps_per_hour)
        day_of_year_not_survived[x] = ceil(resilience_start_timesteps_not_survived[x] / (24*Multinode_Inputs.time_steps_per_hour))
    end        

    traces = PlotlyJS.GenericTrace[]
    push!(traces, PlotlyJS.histogram(x=time_of_day_survived, name="Survived", xbins_start=0, xbins_end=24, xbins_size=1))
    push!(traces, PlotlyJS.histogram(x=time_of_day_not_survived, name="Not Survived", xbins_start=0, xbins_end=24, xbins_size=1)) 
    layout = PlotlyJS.Layout(barmode="stack", title = "$(scenario_name), $(ResilienceEventLength_TimeSteps_Input) Time Step Resilience Event: Distribution of Survival by time of day", xaxis_title = "Time of Day (hour)", yaxis_title="Count")
    p1 = PlotlyJS.plot(traces, layout)
    PlotlyJS.savefig(p1, plot_folder*"/Resilience_Survival_Histogram_By_Time_Of_Day_$(ResilienceEventLength_TimeSteps_Input)_Timestep_Resilience_Event.html")
        
    traces = PlotlyJS.GenericTrace[]
    push!(traces, PlotlyJS.histogram(x=day_of_year_survived, name="Survived", xbins_start=0, xbins_end=371, xbins_size=7))
    push!(traces, PlotlyJS.histogram(x=day_of_year_not_survived, name="Not Survived", xbins_start=0, xbins_end=371, xbins_size=7)) 
    layout = PlotlyJS.Layout(barmode="stack", title = "$(scenario_name), $(ResilienceEventLength_TimeSteps_Input) Time Step Resilience Event: Distribution of Survival by day of year", xaxis_title = "Day of Year (binned in weekly intervals)", yaxis_title="Count")
    p2 = PlotlyJS.plot(traces, layout)
    PlotlyJS.savefig(p2, plot_folder*"/Resilience_Survival_Histogram_By_Day_Of_Year_$(ResilienceEventLength_TimeSteps_Input)_Timestep_Resilience_Event.html")
    
end


function create_distribution_system_map(eng_model_or_path, data_math, coordinates_csv_filepath;
                                        output_filepath="",
                                        loops_per_phase::Union{Nothing,Dict}=nothing,
                                        islands_per_phase::Union{Nothing,Dict}=nothing)
	# This function was generated using AI
    #=
	Creates an interactive overhead map of the distribution system showing buses as points
	and distribution lines/transformers as connecting edges. Uses PlotlyJS so the user
	can zoom/pan freely and hover over any bus to see its name.

	Inputs:
	  eng_model_or_path        : either a file path String to a .dss file, or an already-parsed
	                             PowerModelsDistribution engineering model Dict
	  data_math                : the PowerModelsDistribution math model Dict (obtained via
	                             PowerModelsDistribution.transform_data_model(data_eng))
	  coordinates_csv_filepath : path to a CSV with columns [Bus, Latitude, Longitude]
	  output_filepath          : (optional) if provided, saves the interactive plot as an HTML
	                             file at this path (e.g. "map.html")
	  loops_per_phase          : (optional) Dict mapping phase Int (1, 2, 3) to the
	                             `loop_edges` vector returned by `REopt.detect_network_loops`.
	                             Each entry is a NamedTuple with fields (type, name, f_bus, t_bus, phases).
	                             When supplied, a "Show Loops" button appears that highlights
	                             those loop-closing edges in orange (dashed). The phase-filter
	                             buttons restrict which phase's loops are shown.
	  islands_per_phase        : (optional) Dict mapping phase Int (1, 2, 3) to the
	                             `island_groups` vector returned by `REopt.detect_islanded_buses`.
	                             Each entry is a Vector{Vector{String}} (one bus-name vector
	                             per islanded component). When supplied, a "Show Islands"
	                             button appears that highlights every line whose two endpoints
	                             both lie within the same island group, in red. The
	                             phase-filter buttons restrict which phase's islands are shown.

	Highlight behaviour:
	  - "Show Islands" and "Show Loops" are mutually exclusive (selecting one turns the
	    other off via the "Hide Highlights" option).
	  - When a specific phase is selected, only that phase's islands/loops are highlighted.
	  - When "All Phases" is selected, islands/loops from any phase are highlighted.

	Returns a PlotlyJS plot object. Call display(p) to show it interactively,
	or PlotlyJS.savefig(p, "map.html") to save it.
	=#

	# Accept either a file path or an already-parsed engineering model
	if isa(eng_model_or_path, String)
		eng_model = PowerModelsDistribution.parse_file(eng_model_or_path)
	else
		eng_model = eng_model_or_path
	end

	# Read bus coordinates from CSV with columns [Bus, Latitude, Longitude]
	coords_df = CSV.read(coordinates_csv_filepath, DataFrames.DataFrame)
	coords = Dict(
		lowercase(string(row.Bus)) => (Float64(row.Longitude), Float64(row.Latitude))
		for row in eachrow(coords_df)
	)  # stored as (lon, lat) — x = longitude, y = latitude

	# Build per-bus voltage base lookup from the supplied math model
	bus_vbase = Dict{String, Float64}()
	for (_, bus) in get(data_math, "bus", Dict())
		bus_name = lowercase(string(get(bus, "name", "")))
		vbase = get(bus, "vbase", nothing)
		if !isempty(bus_name) && vbase !== nothing
			bus_vbase[bus_name] = Float64(vbase)
		end
	end
	@info "Voltage bases retrieved from math model for $(length(bus_vbase)) buses"

	traces = PlotlyJS.GenericTrace[]

	# --- Color palette for voltage levels ---
	line_color_palette = ["#c0392b",  # dark red   — highest voltage
	                      "#2471a3",  # blue
	                      "#1e8449",  # green
	                      "#d68910",  # amber
	                      "#7d3c98",  # purple
	                      "#117a65",  # teal
	                      "#e74c3c",  # red
	                      "#1a5276",  # dark blue
	                      "#196f3d",  # dark green
	                      "#7e5109"]  # brown

	# --- Build line coordinate groups: all-phases (voltage-level) and per-phase (phase + voltage-level) ---
	voltage_line_coords = Dict{String, Tuple{Vector{Float64}, Vector{Float64}}}()
	phase_voltage_line_coords = Dict{Int, Dict{String, Tuple{Vector{Float64}, Vector{Float64}}}}(
		1 => Dict{String, Tuple{Vector{Float64}, Vector{Float64}}}(),
		2 => Dict{String, Tuple{Vector{Float64}, Vector{Float64}}}(),
		3 => Dict{String, Tuple{Vector{Float64}, Vector{Float64}}}()
	)

	lines_plotted = 0
	for (_, line) in get(eng_model, "line", Dict())
		f = lowercase(string(line["f_bus"]))
		t = lowercase(string(line["t_bus"]))
		haskey(coords, f) && haskey(coords, t) || continue

		vbase = get(bus_vbase, f, get(bus_vbase, t, nothing))
		vl_key = vbase === nothing ? "Unknown kV" : string(round(vbase, digits=3)) * " kV"

		if !haskey(voltage_line_coords, vl_key)
			voltage_line_coords[vl_key] = (Float64[], Float64[])
		end
		lon1, lat1 = coords[f]
		lon2, lat2 = coords[t]
		push!(voltage_line_coords[vl_key][1], lon1, lon2, NaN)
		push!(voltage_line_coords[vl_key][2], lat1, lat2, NaN)
		lines_plotted += 1

		# Accumulate per-phase, per-voltage-level coordinates from f_connections
		for ph in filter(p -> p in (1, 2, 3), get(line, "f_connections", Int[]))
			if !haskey(phase_voltage_line_coords[ph], vl_key)
				phase_voltage_line_coords[ph][vl_key] = (Float64[], Float64[])
			end
			push!(phase_voltage_line_coords[ph][vl_key][1], lon1, lon2, NaN)
			push!(phase_voltage_line_coords[ph][vl_key][2], lat1, lat2, NaN)
		end
	end

	# Sort voltage levels descending so highest voltage gets the first (darkest red) color
	known_vl_keys = [k for k in keys(voltage_line_coords) if k != "Unknown kV"]
	sort!(known_vl_keys, by = k -> parse(Float64, split(k, " ")[1]), rev = true)
	voltage_levels_sorted = haskey(voltage_line_coords, "Unknown kV") ?
	                        vcat(known_vl_keys, ["Unknown kV"]) : known_vl_keys

	# Add "All Phases" traces — voltage-level colored, visible by default
	for (idx, vl_key) in enumerate(voltage_levels_sorted)
		color = idx <= length(line_color_palette) ? line_color_palette[idx] : "#888888"
		x_data, y_data = voltage_line_coords[vl_key]
		push!(traces, PlotlyJS.scatter(
			x = x_data, y = y_data,
			mode = "lines",
			line = PlotlyJS.attr(color = color, width = 1.5),
			name = "Lines $(vl_key)",
			visible = true,
			hoverinfo = "none"
		))
	end
	n_allphase_traces = length(traces)  # number of All-Phases voltage-level traces

	# Add per-phase traces — one per (phase, voltage level), hidden by default.
	# Each line appears in the trace for every phase it carries (from f_connections),
	# and lines are color-coded by voltage level using the same palette as "All Phases".
	phase_trace_indices = Dict(1 => Int[], 2 => Int[], 3 => Int[])
	for ph in 1:3
		for (idx, vl_key) in enumerate(voltage_levels_sorted)
			haskey(phase_voltage_line_coords[ph], vl_key) || continue
			x_data, y_data = phase_voltage_line_coords[ph][vl_key]
			isempty(x_data) && continue
			color = idx <= length(line_color_palette) ? line_color_palette[idx] : "#888888"
			push!(traces, PlotlyJS.scatter(
				x = x_data, y = y_data,
				mode = "lines",
				line = PlotlyJS.attr(color = color, width = 1.5),
				name = "Phase $(ph) Lines $(vl_key)",
				legendgroup = "phase$(ph)",
				visible = false,
				hoverinfo = "none"
			))
			push!(phase_trace_indices[ph], length(traces))
		end
	end
	n_line_traces = length(traces)  # all-phases traces + per-phase voltage-level traces

	# --- Transformer connections: one trace using NaN separators ---
	x_xfmrs = Float64[]
	y_xfmrs = Float64[]
	xfmrs_plotted = 0
	for (_, xfmr) in get(eng_model, "transformer", Dict())
		buses = lowercase.(string.(xfmr["bus"]))
		for i in 1:(length(buses) - 1)
			f, t = buses[i], buses[i + 1]
			if haskey(coords, f) && haskey(coords, t)
				lon1, lat1 = coords[f]
				lon2, lat2 = coords[t]
				push!(x_xfmrs, lon1, lon2, NaN)
				push!(y_xfmrs, lat1, lat2, NaN)
				xfmrs_plotted += 1
			end
		end
	end
	if !isempty(x_xfmrs)
		push!(traces, PlotlyJS.scatter(
			x = x_xfmrs, y = y_xfmrs,
			mode = "lines",
			line = PlotlyJS.attr(color = "darkorange", width = 1.0),
			name = "Transformers",
			hoverinfo = "none"
		))
	end

	# --- Buses: scatter with hover showing bus name ---
	# Group buses by coordinate so that multiple buses at the same point all appear in the hover label
	bus_coord_groups = Dict{Tuple{Float64,Float64}, Vector{String}}()
	for bus_name in keys(get(eng_model, "bus", Dict()))
		lc = lowercase(string(bus_name))
		if haskey(coords, lc)
			lon, lat = coords[lc]
			key = (lon, lat)
			push!(get!(bus_coord_groups, key, String[]), string(bus_name))
		end
	end
	bus_lons      = Float64[]
	bus_lats      = Float64[]
	bus_names_txt = String[]
	for ((lon, lat), names) in bus_coord_groups
		push!(bus_lons, lon)
		push!(bus_lats, lat)
		push!(bus_names_txt, join(sort(names), "\nand\n"))
	end
	if !isempty(bus_lons)
		push!(traces, PlotlyJS.scatter(
			x = bus_lons, y = bus_lats,
			mode = "markers",
			marker = PlotlyJS.attr(size = 5, color = "red", opacity = 0.85),
			name = "Buses",
			text = bus_names_txt,
			hoverinfo = "text"
		))
	end

	# --- Substation: distinct marker with hover ---
	for (_, vsrc) in get(eng_model, "voltage_source", Dict())
		sub_bus = lowercase(string(vsrc["bus"]))
		if haskey(coords, sub_bus)
			lon, lat = coords[sub_bus]
			push!(traces, PlotlyJS.scatter(
				x = [lon], y = [lat],
				mode = "markers+text",
				marker = PlotlyJS.attr(size = 14, color = "green", symbol = "star", opacity = 1.0),
				name = "Substation",
				text = ["  $(vsrc["bus"])"],
				textposition = "middle right",
				hovertext = ["Substation: $(vsrc["bus"])"],
				hoverinfo = "text"
			))
		end
	end

	# --- Island and loop highlight overlays (one trace per phase per type) ---
	# We render up to 6 overlay traces (3 phases × {islands, loops}). Visibility
	# is controlled by the phase-filter buttons; on/off rendering is controlled
	# by the highlight buttons via the trace `opacity` property. This keeps the
	# two menus independent: phase selection hides non-matching overlays (via
	# `visible=false`), while the highlight button toggles whether the visible
	# overlays are actually drawn (via `opacity=1.0` vs `0.0`).
	island_overlay_indices = Dict{Int, Int}()   # phase -> 1-based trace index
	loop_overlay_indices   = Dict{Int, Int}()

	# Helper: collect set of (f, t) edges where both endpoints sit in the same island group
	function _island_edges_for_phase(groups)
		edge_set = Set{Tuple{String, String}}()
		groups === nothing && return edge_set
		for group in groups
			grp_lc = Set(lowercase.(string.(group)))
			for (_, line) in get(eng_model, "line", Dict())
				f = lowercase(string(line["f_bus"]))
				t = lowercase(string(line["t_bus"]))
				if f in grp_lc && t in grp_lc
					push!(edge_set, (f, t))
				end
			end
			for (_, xfmr) in get(eng_model, "transformer", Dict())
				bb = lowercase.(string.(xfmr["bus"]))
				for i in 1:(length(bb) - 1)
					f, t = bb[i], bb[i + 1]
					if f in grp_lc && t in grp_lc
						push!(edge_set, (f, t))
					end
				end
			end
		end
		return edge_set
	end

	function _edges_to_xy(edge_iter)
		xs = Float64[]; ys = Float64[]
		for (f, t) in edge_iter
			haskey(coords, f) && haskey(coords, t) || continue
			lon1, lat1 = coords[f]
			lon2, lat2 = coords[t]
			push!(xs, lon1, lon2, NaN)
			push!(ys, lat1, lat2, NaN)
		end
		return xs, ys
	end

	# Used to show a message if the user selects islands or loops and the system has none
	any_islands_found = false
	any_loops_found   = false

	if islands_per_phase !== nothing
		for ph in 1:3
			xs, ys = _edges_to_xy(_island_edges_for_phase(get(islands_per_phase, ph, nothing)))
			any_islands_found |= !isempty(xs)
			push!(traces, PlotlyJS.scatter(
				x = xs, y = ys,
				mode = "lines",
				line = PlotlyJS.attr(color = "#e74c3c", width = 6),
				name = "Phase $ph Islands",
				legendgroup = "islands",
				visible = true,    # phase menu controls eligibility
				opacity = 0.0,     # highlight menu controls actual rendering
				hoverinfo = "none",
			))
			island_overlay_indices[ph] = length(traces)
		end
	end

	if loops_per_phase !== nothing
        # AI was used to write this section of code
		# Build a per-phase adjacency list once (lines + switches + transformer pairs
		# that carry that phase). Each adjacency entry stores the neighbor bus plus
		# the canonical edge tuple (f_lc, t_lc) so we can recover the original edge
		# direction when adding it to the overlay.
		function _adj_for_phase(ph::Int)
			adj = Dict{String, Vector{Tuple{String, Tuple{String,String}}}}()
			function _add_edge!(f_raw, t_raw, phases)
				phase_filter_pass = isempty(phases) || (ph in phases)
				phase_filter_pass || return
				f = lowercase(string(f_raw)); t = lowercase(string(t_raw))
				push!(get!(adj, f, Tuple{String, Tuple{String,String}}[]), (t, (f, t)))
				push!(get!(adj, t, Tuple{String, Tuple{String,String}}[]), (f, (f, t)))
			end
			for (_, line) in get(eng_model, "line", Dict())
				_add_edge!(line["f_bus"], line["t_bus"], Vector{Int}(get(line, "f_connections", Int[])))
			end
			for (_, sw) in get(eng_model, "switch", Dict())
				_add_edge!(sw["f_bus"], sw["t_bus"], Vector{Int}(get(sw, "f_connections", Int[])))
			end
			for (_, xfmr) in get(eng_model, "transformer", Dict())
				bb = xfmr["bus"]
				conns = get(xfmr, "connections", Vector{Vector{Int}}())
				for i in 1:(length(bb) - 1)
					phs = !isempty(conns) && i <= length(conns) ? Vector{Int}(conns[i]) : Int[]
					_add_edge!(bb[i], bb[i + 1], phs)
				end
			end
			return adj
		end

		# BFS from src to dst in `adj`, treating the single closing edge as removed.
		# Returns Vector{Tuple{String,String}} of edges along the path (or empty).
		function _path_edges(adj, src::String, dst::String, blocked::Tuple{String,String})
			haskey(adj, src) || return Tuple{String,String}[]
			haskey(adj, dst) || return Tuple{String,String}[]
			parent_edge = Dict{String, Tuple{String,String}}()  # node -> edge used to reach it
			parent      = Dict{String, String}()                 # node -> predecessor
			q = String[src]
			visited = Set{String}([src])
			found = false
			while !isempty(q)
				u = popfirst!(q)
				u == dst && (found = true; break)
				for (v, etup) in get(adj, u, ())
					# Skip the closing edge (compare both orientations)
					(etup == blocked || etup == (blocked[2], blocked[1])) && continue
					v in visited && continue
					push!(visited, v)
					parent[v]      = u
					parent_edge[v] = etup
					push!(q, v)
				end
			end
			found || return Tuple{String,String}[]
			edges = Tuple{String,String}[]
			cur = dst
			while cur != src
				push!(edges, parent_edge[cur])
				cur = parent[cur]
			end
			return edges
		end

		for ph in 1:3
			edges_ph = get(loops_per_phase, ph, nothing)
			loop_edge_set = Set{Tuple{String,String}}()
			if edges_ph !== nothing && !isempty(edges_ph)
				adj = _adj_for_phase(ph)
				for e in edges_ph
					f = lowercase(string(e.f_bus))
					t = lowercase(string(e.t_bus))
					push!(loop_edge_set, (f, t))                      # closing edge itself
					for pe in _path_edges(adj, f, t, (f, t))          # rest of the cycle
						push!(loop_edge_set, pe)
					end
				end
			end
			xs, ys = _edges_to_xy(loop_edge_set)
			any_loops_found |= !isempty(xs)
			push!(traces, PlotlyJS.scatter(
				x = xs, y = ys,
				mode = "lines",
				line = PlotlyJS.attr(color = "#f39c12", width = 6, dash = "4px,3px"),
				name = "Phase $ph Loops",
				legendgroup = "loops",
				visible = true,
				opacity = 0.0,
				hoverinfo = "none",
			))
			loop_overlay_indices[ph] = length(traces)
		end
	end

	overlay_island_idx_set = Set(values(island_overlay_indices))
	overlay_loop_idx_set   = Set(values(loop_overlay_indices))
	overlay_all_idx_set    = union(overlay_island_idx_set, overlay_loop_idx_set)
	has_overlays           = !isempty(overlay_all_idx_set)

	# --- Phase-filter buttons ---
	# Build per-button visibility arrays (one Bool per trace).
	# Traces i <= n_allphase_traces : All-Phases voltage-level traces
	# Traces in phase_trace_indices[p] : Phase p voltage-level traces
	# Overlay traces (islands/loops) : visible only on matching-phase view (or "All Phases")
	# All other traces (transformers, buses, substation) : always visible
	n_total_traces = length(traces)
	all_indices    = collect(0:(n_total_traces - 1))  # 0-based for Plotly.js

	function _vis_for_phase(p::Union{Symbol,Int})
		# p == :all → All-Phases view; p ∈ {1,2,3} → that phase only
		vis = Vector{Bool}(undef, n_total_traces)
		for i in 1:n_total_traces
			if i <= n_allphase_traces
				vis[i] = (p === :all)
			elseif i <= n_line_traces
				vis[i] = (p !== :all) && (i in phase_trace_indices[p])
			elseif i in overlay_all_idx_set
				if p === :all
					vis[i] = true
				else
					vis[i] = (get(island_overlay_indices, p, -1) == i) ||
					         (get(loop_overlay_indices,   p, -1) == i)
				end
			else
				vis[i] = true   # transformer / bus / substation
			end
		end
		return vis
	end

	vis_all    = _vis_for_phase(:all)
	vis_phase1 = _vis_for_phase(1)
	vis_phase2 = _vis_for_phase(2)
	vis_phase3 = _vis_for_phase(3)

	# --- Highlight buttons (only created when overlay data is supplied) ---
	# Each highlight button writes ONLY the `opacity` attribute on overlay traces,
	# leaving the `visible` state set by the phase-filter menu untouched. The two
	# menus therefore compose cleanly: an overlay is drawn iff phase-filter set it
	# visible AND the active highlight button set its opacity > 0.
	overlay_indices_sorted = sort(collect(overlay_all_idx_set))
	overlay_indices_0based = overlay_indices_sorted .- 1
	opacity_none    = [0.0  for _ in overlay_indices_sorted]
	opacity_islands = [i in overlay_island_idx_set ? 1.0 : 0.0 for i in overlay_indices_sorted]
	opacity_loops   = [i in overlay_loop_idx_set   ? 1.0 : 0.0 for i in overlay_indices_sorted]

	phase_menu = PlotlyJS.attr(
		type       = "buttons",
		direction  = "right",
		showactive = true,
		x = 0.5,  xanchor = "center",
		y = 1.12, yanchor = "bottom",
		pad = PlotlyJS.attr(t = 2, b = 2, l = 4, r = 4),
		buttons = [
			PlotlyJS.attr(
				label  = "All Phases",
				method = "restyle",
				args   = [Dict("visible" => vis_all), all_indices]
			),
			PlotlyJS.attr(
				label  = "Phase 1",
				method = "restyle",
				args   = [Dict("visible" => vis_phase1), all_indices]
			),
			PlotlyJS.attr(
				label  = "Phase 2",
				method = "restyle",
				args   = [Dict("visible" => vis_phase2), all_indices]
			),
			PlotlyJS.attr(
				label  = "Phase 3",
				method = "restyle",
				args   = [Dict("visible" => vis_phase3), all_indices]
			),
		]
	)

	# Text to the right of the highlight buttons (annotation 0 in the layout), which says when there are no islands or loops in the system.
	# A message is only given if the islands (or loops) were checked, i.e. the islands_per_phase (or loops_per_phase) input was supplied.
	no_islands_message = (islands_per_phase !== nothing && !any_islands_found) ? "There are no islands in this system" : ""
	no_loops_message   = (loops_per_phase   !== nothing && !any_loops_found)   ? "There are no loops in this system"   : ""
	highlight_message_annotation = PlotlyJS.attr(
		text = "", xref = "paper", yref = "paper",
		x = 0.78, xanchor = "left", y = 1.04, yanchor = "bottom",
		showarrow = false, font = PlotlyJS.attr(size = 13, color = "#c0392b"),
	)

	menus = Any[phase_menu]
	if has_overlays
		highlight_menu = PlotlyJS.attr(
			type       = "buttons",
			direction  = "right",
			showactive = true,
			x = 0.5,  xanchor = "center",
			y = 1.04, yanchor = "bottom",
			pad = PlotlyJS.attr(t = 2, b = 2, l = 4, r = 4),
			buttons = [
				PlotlyJS.attr(
					label  = "Hide Highlights",
					method = "update",
					args   = [Dict("opacity" => opacity_none), Dict("annotations[0].text" => ""), overlay_indices_0based]
				),
				PlotlyJS.attr(
					label  = "Show Islands",
					method = "update",
					args   = [Dict("opacity" => opacity_islands), Dict("annotations[0].text" => no_islands_message), overlay_indices_0based]
				),
				PlotlyJS.attr(
					label  = "Show Loops",
					method = "update",
					args   = [Dict("opacity" => opacity_loops), Dict("annotations[0].text" => no_loops_message), overlay_indices_0based]
				),
			]
		)
		push!(menus, highlight_menu)
	end

	layout = PlotlyJS.Layout(
		title = "Distribution System Map",
		xaxis = PlotlyJS.attr(
			title = "Longitude",
			showgrid = true,
			zeroline = false,
			scaleanchor = "y",    # keep aspect ratio equal so network is not distorted
			scaleratio = 1
		),
		yaxis = PlotlyJS.attr(title = "Latitude", showgrid = true, zeroline = false),
		hovermode = "closest",
		showlegend = true,
		margin = PlotlyJS.attr(t = 110),   # extra top margin so the button rows sit above the plot
		updatemenus = menus,
		annotations = [highlight_message_annotation],
	)

	p = PlotlyJS.plot(traces, layout)

	if output_filepath != ""
		PlotlyJS.savefig(p, output_filepath)
		println("Interactive map saved to: $output_filepath")
	end

	n_buses_mapped = sum(length(v) for v in values(bus_coord_groups); init=0)
	n_buses_total  = length(get(eng_model, "bus", Dict()))
	println("Mapped $n_buses_mapped of $n_buses_total buses ($(n_buses_total - n_buses_mapped) had no coordinates in CSV)")
	println("Drew $lines_plotted lines and $xfmrs_plotted transformer connections")
	println("Voltage levels found: $(join(voltage_levels_sorted, ", "))")

	return p
end


function Create_Multiphase_Voltage_Plot(results, TimeStamp, voltage_plot_time_step, folder; file_suffix="")
    # This function was generated using AI.
    # Creates an interactive html plot (using PlotlyJS) of the per unit voltage at each bus. Each phase is a different color, and clicking a phase in the legend hides or shows it.
    # Buttons select the average, maximum, or minimum voltage over the PMD time steps, and a slider selects the voltage at an individual PMD time step.
    # The voltage_plot_time_step input (a PMD time step) is the time step that is shown when the plot is first opened.
    Multinode_Inputs = results["Multinode_Inputs"]
    data_eng = results["PMD_data_eng"]
    PMD_nw = results["PMD_results"]["nw"]

    DistancesToSourcebus = distances_from_substation_using_line_buses(Multinode_Inputs, data_eng)

    PMD_time_steps = sort(parse.(Int, collect(keys(PMD_nw))))
    n_time_steps = length(PMD_time_steps)

    # Collect the per unit voltage of each phase at each bus for every PMD time step
    bus_data = Dict{String,Any}[]
    phases_in_results = Set{Int}()
    for bus in sort(string.(collect(keys(DistancesToSourcebus))))
        haskey(PMD_nw[string(PMD_time_steps[1])]["bus"], bus) || continue
        terminals = haskey(data_eng["bus"], bus) ? data_eng["bus"][bus]["terminals"] : Int[]

        voltages_by_phase = Dict{Int,Vector{Union{Nothing,Float64}}}()
        for (index, PMD_time_step) in enumerate(PMD_time_steps)
            phase_voltages = multiphase_bus_voltages_pu(PMD_nw[string(PMD_time_step)]["bus"][bus], terminals)
            for (phase, voltage) in phase_voltages
                voltages = get!(() -> Union{Nothing,Float64}[nothing for _ in 1:n_time_steps], voltages_by_phase, phase)
                voltages[index] = voltage
            end
        end
        isempty(voltages_by_phase) && continue

        union!(phases_in_results, keys(voltages_by_phase))
        push!(bus_data, Dict("id" => bus,
                             "x" => Float64(DistancesToSourcebus[bus]),
                             "v" => Dict(string(phase) => voltages for (phase, voltages) in voltages_by_phase)))
    end
    isempty(bus_data) && throw(@error("Bus voltage results data is not available"))

    # Collect the lines and transformers that connect the buses
    bus_ids = Set(bus["id"] for bus in bus_data)
    links = Dict{String,Any}[]
    for name in sort(string.(collect(keys(data_eng["line"]))))
        line = data_eng["line"][name]
        f_bus, t_bus = string(line["f_bus"]), string(line["t_bus"])
        (f_bus in bus_ids && t_bus in bus_ids) || continue
        phases = sort(filter(p -> p in 1:3, Int.(get(line, "f_connections", Int[]))))
        push!(links, Dict("f" => f_bus, "t" => t_bus, "phases" => phases, "kind" => "line"))
    end
    for name in sort(string.(collect(keys(get(data_eng, "transformer", Dict())))))
        transformer = data_eng["transformer"][name]
        transformer_buses = string.(get(transformer, "bus", String[]))
        connections = get(transformer, "connections", [])
        for i in 1:(length(transformer_buses) - 1)
            (transformer_buses[i] in bus_ids && transformer_buses[i+1] in bus_ids) || continue
            phases = i <= length(connections) ? sort(filter(p -> p in 1:3, Int.(connections[i]))) : Int[]
            push!(links, Dict("f" => transformer_buses[i], "t" => transformer_buses[i+1], "phases" => phases, "kind" => "transformer"))
        end
    end

    REopt_time_steps = collect(Iterators.flatten(Multinode_Inputs.PMD_time_steps)) # Flatten so that inputs like [1:24] and [1,2,3] are both handled
    REopt_time_steps_known = length(REopt_time_steps) == n_time_steps
    initial_time_step = clamp(voltage_plot_time_step, 1, n_time_steps)

    bus_x = Dict(bus["id"] => bus["x"] for bus in bus_data)
    phases = sort(collect(phases_in_results))
    phase_colors = Dict(1 => "#d62728", 2 => "#1f77b4", 3 => "#2ca02c")

    # Each data choice (average, maximum, minimum, or the voltage at one time step) is drawn as its own set of traces.
    # The menu buttons and the slider show one choice at a time by changing which traces are visible.
    values_present(voltages) = [v for v in voltages if v !== nothing]
    data_choices = Any[
        (name = "Average voltage", hover_name = "Average voltage", title = "average voltage over all PMD time steps",
         value = voltages -> (present = values_present(voltages); isempty(present) ? nothing : sum(present) / length(present))),
        (name = "Maximum voltage", hover_name = "Maximum voltage", title = "maximum voltage over all PMD time steps",
         value = voltages -> (present = values_present(voltages); isempty(present) ? nothing : maximum(present))),
        (name = "Minimum voltage", hover_name = "Minimum voltage", title = "minimum voltage over all PMD time steps",
         value = voltages -> (present = values_present(voltages); isempty(present) ? nothing : minimum(present))),
    ]
    for t in 1:n_time_steps
        reopt_label = REopt_time_steps_known ? " (REopt time step $(REopt_time_steps[t]))" : ""
        push!(data_choices, (name = "Time step $(t)", hover_name = "Voltage", title = "PMD time step $(t)"*reopt_label,
                             value = voltages -> voltages[t]))
    end
    initial_choice = length(data_choices) - n_time_steps + initial_time_step

    traces = PlotlyJS.GenericTrace[]
    trace_indices_for_choice = Vector{Int}[]
    for (choice_index, choice) in enumerate(data_choices)
        trace_indices = Int[]
        is_visible = (choice_index == initial_choice)

        for phase in phases
            color = phase_colors[phase]
            group_name = "Phase $(phase)"

            heights = Dict{String,Float64}()
            for bus in bus_data
                haskey(bus["v"], string(phase)) || continue
                value = choice.value(bus["v"][string(phase)])
                value === nothing || (heights[bus["id"]] = value)
            end
            isempty(heights) && continue

            for kind in ("line", "transformer")
                x = Union{Nothing,Float64}[]
                y = Union{Nothing,Float64}[]
                for link in links
                    link["kind"] == kind || continue
                    (isempty(link["phases"]) || phase in link["phases"]) || continue
                    (haskey(heights, link["f"]) && haskey(heights, link["t"])) || continue
                    append!(x, [bus_x[link["f"]], bus_x[link["t"]], nothing])
                    append!(y, [heights[link["f"]], heights[link["t"]], nothing])
                end
                isempty(x) && continue
                push!(traces, PlotlyJS.scatter(x = x, y = y, mode = "lines", hoverinfo = "skip", showlegend = false, legendgroup = group_name, visible = is_visible,
                                               line = PlotlyJS.attr(width = 1.125, color = color, dash = kind == "line" ? "solid" : "4px,2px")))
                push!(trace_indices, length(traces))
            end

            bus_ids_with_data = [bus["id"] for bus in bus_data if haskey(heights, bus["id"])]
            hover_text = ["Bus $(id)<br>$(group_name)<br>$(choice.hover_name) (p.u.): $(round(heights[id], digits = 6))" for id in bus_ids_with_data]
            push!(traces, PlotlyJS.scatter(x = [bus_x[id] for id in bus_ids_with_data], y = [heights[id] for id in bus_ids_with_data],
                                           mode = "markers", name = group_name, legendgroup = group_name, showlegend = true, visible = is_visible,
                                           hovertext = hover_text, hoverinfo = "text", marker = PlotlyJS.attr(size = 6, color = color)))
            push!(trace_indices, length(traces))
        end
        push!(trace_indices_for_choice, trace_indices)
    end

    # For each data choice, the list that sets which traces are visible, and the plot title
    visibility_for_choice = [[i in trace_indices for i in 1:length(traces)] for trace_indices in trace_indices_for_choice]
    title_for_choice = ["Voltage at each bus: "*choice.title for choice in data_choices]
    # The slider's own current value display cannot be changed by the buttons, so a text annotation (annotation number 3, which is index 2 in the plotting library) shows the slider status instead
    time_step_status_annotation = "annotations[2].text"
    time_step_status_when_buttons_selected = "Individual time step not shown because the maximum, average, or minimum voltage button was selected"
    update_args(choice_index, status_text) = [Dict("visible" => visibility_for_choice[choice_index]),
                                              Dict("title.text" => title_for_choice[choice_index], time_step_status_annotation => status_text)]

    # Buttons for the average, maximum, and minimum voltage, placed beneath the legend
    buttons = [PlotlyJS.attr(label = data_choices[i].name, method = "update", args = update_args(i, time_step_status_when_buttons_selected)) for i in 1:3]
    update_menus = [PlotlyJS.attr(type = "buttons", direction = "down", buttons = buttons, active = -1, showactive = true,
                                  x = 1.02, xanchor = "left", y = 0.7, yanchor = "top")]

    # Slider for the individual time steps (only some of the steps are labeled when there are many time steps)
    time_step_status(t) = "Individual time step (PMD time step): $(t)"
    label_every = max(1, ceil(Int, n_time_steps / 20))
    slider_steps = [PlotlyJS.attr(label = ((t - 1) % label_every == 0 || t == n_time_steps) ? string(t) : "", method = "update", args = update_args(3 + t, time_step_status(t))) for t in 1:n_time_steps]
    sliders = [PlotlyJS.attr(active = initial_time_step - 1, steps = slider_steps, x = 0.05, len = 0.9, y = -0.12, pad = PlotlyJS.attr(t = 20),
                             currentvalue = PlotlyJS.attr(visible = false))]

    available_time_steps_label = "Available PMD time steps: 1 to $(n_time_steps)"
    REopt_time_steps_known && (available_time_steps_label *= " (REopt time steps: "*compress_integer_ranges(REopt_time_steps)*")")
    annotations = [PlotlyJS.attr(text = available_time_steps_label, xref = "paper", yref = "paper", x = 0.0, y = -0.35, xanchor = "left", showarrow = false),
                   PlotlyJS.attr(text = "Solid lines: distribution lines<br>Dashed lines: transformers", xref = "paper", yref = "paper", x = 1.02, y = 0.0, xanchor = "left", yanchor = "bottom",
                                 align = "left", showarrow = false, bordercolor = "black", borderwidth = 1, borderpad = 4, bgcolor = "white"),
                   PlotlyJS.attr(text = time_step_status(initial_time_step), xref = "paper", yref = "paper", x = 0.05, y = -0.125, xanchor = "left", yanchor = "top", showarrow = false)]

    # Use the same y axis range for every data choice, based on the voltages over all buses, phases, and PMD time steps
    all_voltages = [v for bus in bus_data for voltages in values(bus["v"]) for v in voltages if v !== nothing]
    y_min, y_max = extrema(all_voltages)
    y_padding = max(0.1 * (y_max - y_min), 0.005)
    y_axis_range = [y_min - y_padding, y_max + y_padding]

    layout = PlotlyJS.Layout(title_text = title_for_choice[initial_choice], xaxis_title_text = "Distance from Substation", yaxis_title_text = "Per Unit Voltage", yaxis_range = y_axis_range,
                             legend_title_text = "Click a phase to hide or show it", hovermode = "closest", height = 740,
                             margin = PlotlyJS.attr(t = 120, b = 180), updatemenus = update_menus, sliders = sliders, annotations = annotations)
    figure = PlotlyJS.Plot(traces, layout)

    # As in Create_Voltage_Plot, the plotly.js library is not embedded in the html file (the file links to it instead)
    PlotlyJS.savefig(figure, folder*"/MultiphaseVoltagePlot_InteractivePlot"*file_suffix*".html")
end


function BusVoltageViolationPercentages(results, Multinode_Inputs, bus_key_values)
    # This function was generated with the assistance of AI
    percentages = Dict{String, Float64}()

    if !Multinode_Inputs.allow_bus_voltage_violations
        return percentages
    end

    diagnostics = get(results, "model_diagnostics_bus_voltage_violations", nothing)
    if !(diagnostics isa AbstractDict)
        return percentages
    end

    number_of_PMD_time_steps = length(Multinode_Inputs.PMD_time_steps)
    violation_counts_by_bus = Dict{String, Int}()
    for (key, violations) in diagnostics
        if startswith(string(key), "node_") && violations isa AbstractDict
            violation_counts_by_bus[lowercase(replace(string(key), r"^node_" => ""))] = length(violations) # The number of time steps with a violation
        end
    end

    for bus in bus_key_values
        count = get(violation_counts_by_bus, lowercase(string(bus)), 0)
        if count > 0
            percentages[bus] = 100 * count / number_of_PMD_time_steps
        end
    end

    return percentages
end


function LineFlowViolationsForMap(results, Multinode_Inputs, line_key_values)
    # This function was generated with the assistance of AI
    violations = Dict{String, Any}()

    if !Multinode_Inputs.allow_line_flow_constraint_violations
        return violations
    end

    line_flow_results = get(results, "line_flow_violation_results", nothing)
    if !(line_flow_results isa AbstractDict)
        return violations
    end

    line_names_by_lowercase_name = Dict(lowercase(string(line)) => string(line) for line in line_key_values)
    for (line, line_results) in line_flow_results["lines_with_violations"]
        if haskey(line_names_by_lowercase_name, lowercase(string(line)))
            violations[line_names_by_lowercase_name[lowercase(string(line))]] = line_results
        end
    end

    return violations
end


function TransformerViolationsForMap(results, Multinode_Inputs, bus_cords)
    # This function was generated with the assistance of AI
    
    violations = Dict{String, Dict{String, Any}}()

    if !Multinode_Inputs.allow_transformer_power_violation
        return violations
    end

    transformer_results = get(results, "transformer_power_violation_results", nothing)
    if !(transformer_results isa AbstractDict)
        return violations
    end

    data_eng_transformers = Dict(lowercase(string(name)) => transformer for (name, transformer) in get(get(results, "PMD_data_eng", Dict()), "transformer", Dict()))

    hover_lines_by_busses = Dict{Tuple{String, String}, Vector{String}}()
    for transformer in sort(collect(keys(transformer_results["transformers_with_violations"])))
        r = transformer_results["transformers_with_violations"][transformer]
        lowercase_name = lowercase(string(transformer))

        # The transformer is identified by its name in PMD, or by the name of the line that represents it in the simple powerflow model (xfmr_line_bus1_bus2)
        if haskey(data_eng_transformers, lowercase_name)
            bus1 = lowercase(string(data_eng_transformers[lowercase_name]["bus"][1]))
            bus2 = lowercase(string(data_eng_transformers[lowercase_name]["bus"][2]))
        else
            line_interpretation = match(r"^xfmr_line_(.+)_([^_]+)$", lowercase_name)
            if line_interpretation === nothing
                continue
            end
            bus1 = line_interpretation.captures[1]
            bus2 = line_interpretation.captures[2]
        end
        if !haskey(bus_cords, bus1) || !haskey(bus_cords, bus2)
            continue
        end

        hover_line = "Transformer: $(transformer)<br>Power violation in $(round(r["percent_of_modeled_time_steps_with_violation"], digits=1))% of the modeled time steps<br>Maximum power: $(r["maximum_power_percent_of_rating"])% of the rating"
        push!(get!(hover_lines_by_busses, (bus1, bus2), String[]), hover_line)
    end

    for ((bus1, bus2), hover_lines) in hover_lines_by_busses
        violations[bus1*" to "*bus2] = Dict("x" => (bus_cords[bus1][2] + bus_cords[bus2][2]) / 2,
                                            "y" => (bus_cords[bus1][1] + bus_cords[bus2][1]) / 2,
                                            "hover_text" => join(hover_lines, "<br><br>"))
    end

    return violations
end


function distances_from_substation_using_line_buses(Multinode_Inputs, data_eng)
    # This function was generated with the assistance of AI
    # Returns a dictionary with the distance (the sum of the line lengths along the path) from the substation to each bus.
    # REopt.DetermineDistanceFromSourcebus finds the lines on a path by assuming that the line names are "line<bus1>_<bus2>", which gives
    # distances of zero when the lines have other names. Here, the lines are instead matched using their from and to buses.
    paths = REopt.DetermineDistanceFromSourcebus(Multinode_Inputs, data_eng)[4]

    segment_lengths = Dict{Tuple{String,String},Float64}()
    for (name, line) in data_eng["line"]
        f_bus, t_bus = string(line["f_bus"]), string(line["t_bus"])
        line_length = Float64(get(line, "length", 0.0))
        get!(segment_lengths, (f_bus, t_bus), line_length)
        get!(segment_lengths, (t_bus, f_bus), line_length)
    end

    # Transformers and switches are not lines, so they do not add any distance
    distances = Dict{String,Float64}()
    for (bus, path) in paths
        distances[string(bus)] = sum((get(segment_lengths, (string(path[j]), string(path[j+1])), 0.0) for j in 1:(length(path)-1)); init = 0.0)
    end

    if all(iszero, values(distances))
        @warn "The line lengths in the network data are all zero, so the distance from the substation in the multiphase voltage plot is the number of segments from the substation instead."
        for (bus, path) in paths
            distances[string(bus)] = Float64(length(path) - 1)
        end
    end

    return distances
end


function multiphase_bus_voltages_pu(bus_result, terminals)
    # This function was generated with the assistance of AI.
    # Returns a dictionary of the per unit voltage magnitude for each phase (1, 2, or 3) at a bus, for one PMD time step
    apply_to_values(f, x) = x isa AbstractDict ? Dict(k => f(v) for (k, v) in x) : [f(v) for v in x]
    
    if haskey(bus_result, "w")
        magnitudes = apply_to_values(w -> sqrt(max(w, 0.0)), bus_result["w"]) # "w" is the per unit voltage squared; the square root gives the per unit voltage, as in Create_Voltage_Plot
    elseif haskey(bus_result, "Wr")
        Wr = bus_result["Wr"]
        n_entries = Wr isa AbstractMatrix ? size(Wr, 1) : length(Wr)
        magnitudes = [sqrt(max(Wr isa AbstractMatrix ? Wr[i, i] : Wr[i][i], 0.0)) for i in 1:n_entries]
    else
        throw(@error("Bus voltage results data is not available"))
    end

    phase_voltages = Dict{Int,Float64}()
    if magnitudes isa AbstractDict
        for (key, magnitude) in magnitudes
            phase = key isa Integer ? Int(key) : tryparse(Int, string(key))
            phase in 1:3 && (phase_voltages[phase] = Float64(magnitude))
        end
    else
        # The voltage entries follow the order of the bus terminals; the neutral terminal (4) might or might not be included in the results
        terminals = collect(terminals)
        if length(terminals) != length(magnitudes)
            terminals_without_neutral = filter(!=(4), terminals)
            terminals = length(terminals_without_neutral) == length(magnitudes) ? terminals_without_neutral : collect(1:length(magnitudes))
        end
        for (i, terminal) in enumerate(terminals)
            terminal in 1:3 && (phase_voltages[Int(terminal)] = Float64(magnitudes[i]))
        end
    end

    return phase_voltages
end


function compress_integer_ranges(values)
    # This function was generated with the assistance of AI.
    # Converts a vector of integers into a compact label, for example [1,2,3,7,9,10] becomes "1-3, 7, 9-10"
    sorted_values = sort(unique(Int.(values)))
    isempty(sorted_values) && return ""
    pieces = String[]
    range_start = previous = sorted_values[1]
    for value in vcat(sorted_values[2:end], [nothing])
        if value !== nothing && value == previous + 1
            previous = value
            continue
        end
        push!(pieces, range_start == previous ? string(range_start) : string(range_start, "-", previous))
        if value !== nothing
            range_start = previous = value
        end
    end
    return join(pieces, ", ")
end







