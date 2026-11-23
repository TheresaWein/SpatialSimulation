/**
* Name: Vierkaser_verification_students
* Author: Gudrun WALLENTIN
* Tags: agent movement, agent-agent interaction, agent-CA interaction, flocking, verification
*
* Description: Vierkaser model (behaviour: grazing on a biomass grid, flocking, a lead cow
*              that leaves for a better pasture when the grass around her is exhausted, and
*              followers that pick up her travelling from her observed movement alone),
*              with validation export.
*              Two randomly selected cows (Hansel_sim, Susi_sim) write their
*              location to CSV at the simulation steps closest to the real
*              GPS observation times in Hansel2025.gpx / Susi2025.gpx.
*
*              Simulation clock: 1 cycle = 15 min real time
*              Run period: 2025-06-06 09:00  to  2025-09-07 11:00  (8937 cycles)
*
*              Before first run: execute prepare_export_cycles.py to generate
*              hansel_export_cycles.csv and susi_export_cycles.csv in includes/.
*/

model Verification_Challenge_fix

global  {

// Intergrating external files of the property ("vierkaser_") and of the grassland within it ("pasture_")
	file vierkaser_file <- file("../includes/pasture.geojson");
	file pasture_hirschanger_file <- file("../includes/hirschanger.geojson");
	file pasture_lower_file <- file("../includes/meadow.geojson");
	file pasture_cutback2020_file <- file("../includes/cleaned_areas_2020.geojson");
	file pasture_cutback2021_file <- file("../includes/cleaned_areas_2021.geojson");
	file pasture_cutback2022_file <- file("../includes/cleaned_areas_2022.geojson");
	file pasture_cutback2023_file <- file("../includes/cleaned_areas_2023.geojson");
	file pasture_cutback2024_file <- file("../includes/cleaned_areas_2024.geojson");
	file pasture_cutback2025_file <- file("../includes/cleaned_areas_2025.geojson");

	geometry shape <- envelope(vierkaser_file);
	geometry vierkaser_polygon; //entire area, where the farmer has pasture rights (grassland AND shrubs)
	geometry pasture_hirschanger;
	geometry pasture_lower;
	geometry pasture_cutback2020;
	geometry pasture_cutback2021;
	geometry pasture_cutback2022;
	geometry pasture_cutback2023;
	geometry pasture_cutback2024;
	geometry pasture_cutback2025;
	geometry pasture_polygon; //entire area, at which there is an actual pasture (i.e. grass, not shrubs)
	list<grass> pasture_cells;    //grid cells of the grassland only
	list<grass> vierkaser_cells;  //grid cells of the whole property, shrubs included

	//the individual pastures, for the biomass chart (the cutbacks are pooled,
	//except Schoenkopf - the big area in the east that was cleared in 2023)
	list<grass> cells_hirschanger;
	list<grass> cells_lower;
	list<grass> cells_schoenkopf;
	list<grass> cells_cutbacks;

	
	
//speeds are given in metres per hour; time step of model: 15 minutes
	float cow_amplitude <- 60.0 ;
	//step = the duration of 1 cycle
	float step <- 15 #minutes;
	date starting_date <- date("2025-06-06 09:00:00");
	
// Adding parameters to each type of cows	
	int no_of_calves <- 0 ; //Kalb
	int no_of_weaned_calves <- 9 ; //Jungvieh
	int no_of_suckler_cows <- 0 ; //säugende Mutterkuh
	int no_of_dry_cows <- 1 ; // trockene Mutterkühe

// flocking parameters
	float min_separation <- 15.0#m  min: 1.0  max: 150.0#m ;
	int max_separate_turn <- 15 min: 0 max: 50;
	int max_cohere_turn <- 15 min: 0 max: 50;
	int max_align_turn <- 16 min: 0 max: 50;
	float vision <- 300.0#m  min: 0.0  max: 500.0#m ;

	//>> FIX error 1: unit #m/#h added. Before: "float cow_speed <- 150.0 ;" was read as 150 m/s,
	//>> so all distances per cycle were 3,600 times too large (e.g. travel_threshold 202,500 m
	//>> instead of 56.25 m, perception_radius 135,000 m instead of 37.5 m).
	float cow_speed <- 150.0 #m/#h;
	float speed_weight_flocking;
	float speed_weight_grazing;
	float speed_weight_following;
	float speed_weight_leading;
	float speed_weight_travelling;

	// a cow counts as "moving fast" if it covered more than this distance during the previous cycle
	// (set in init to 1.5 times the distance a cow covers in one cycle at base speed)
	float travel_threshold;

	// how far a cow senses the grass around it: as far as it could walk within one cycle if
	// it spent its whole speed budget on it (set in init). This is wider than the action_area
	// it actually reaches while grazing, and it is used to judge the quality of the pasture
	// the cow is standing on - never to pick the cell it moves to.
	float perception_radius;
	// below this biomass the lead cow considers the grass around her to be exhausted
	float grass_quality_threshold <- 1.5;
	// a new pasture has to be at least this far away to be worth travelling to
	float min_travel_distance <- 300.0#m;
	// the lead cow considers herself arrived within this distance of her target
	float arrival_distance <- 20.0#m;

	// DEBUG: pause when the lead cow sets off and when she arrives, and refresh the map every cycle
	bool pause_on_travel <- true;

	//>> ADDED: switches the pasture outlines and their legend on the map on and off
	//>> (checkbox "Show pasture boundaries" in the experiment's parameter panel).
	bool show_pasture_boundaries <- true;

	//>> DEBUG error 3: number of cycles so far in which the followers read MORE than one
	//>> displacement value (updated in reflex count_error3). Correct model: stays 0.
	int cycles_with_different_values <- 0;

	//>> DEBUG error 2: counters for the monitors (updated in reflex count_error2).
	//>> Only cows ON the pasture count (branch A of move_to_grass): cows outside the pasture
	//>> may graze a cell they do not stand on (conceptual design, step 5).
	//>> all cases so far of a cow on the pasture with a grazed cell (one per cow and cycle)
	int error2_on_pasture_cases <- 0;
	//>> of these, the cases in which the cow did NOT stand on her grazed cell (> 3.54 m away)
	int error2_away_cases <- 0;

	// the one cow that leads the herd to a new pasture (set once in init)
	cows lead_cow;

	// validation export: two tracked cows
	cows Hansel_sim;
	cows Susi_sim;

	// sorted cycle numbers at which each tracked cow exports its location
	list<int> hansel_export_cycles;
	list<int> susi_export_cycles;
	int hansel_idx <- 0;
	int susi_idx   <- 0;

	file hansel_cycles_file <- csv_file("../includes/hansel_export_cycles.csv", false);
	file susi_cycles_file   <- csv_file("../includes/susi_export_cycles.csv",   false);

	// output files of this run (set in init, so every run gets its own file)
	string hansel_out;
	string susi_out;

	// returns the first free file name: base.csv, base_1.csv, base_2.csv, ...
	string new_result_file (string base) {
		string file_name <- base + ".csv";
		int i <- 1;
		loop while: file_exists(file_name) {
			file_name <- base + "_" + i + ".csv";
			i <- i + 1;
		}
		return file_name;
	}

//create the agents and objects with their variables
	init {
		// "fast" = more than 1.5 times the distance a cow covers in one cycle at base speed
		travel_threshold <- 1.5 * cow_speed * step;
		// a cow senses the grass as far as it could walk within one cycle
		perception_radius <- cow_speed * step;

		vierkaser_polygon <- geometry(vierkaser_file);
		pasture_hirschanger <- geometry(pasture_hirschanger_file);
		pasture_lower <- geometry(pasture_lower_file);
		pasture_cutback2020 <- geometry(pasture_cutback2020_file);
		pasture_cutback2021 <- geometry(pasture_cutback2021_file);
		pasture_cutback2022 <- geometry(pasture_cutback2022_file);
		pasture_cutback2023 <- geometry(pasture_cutback2023_file);
		pasture_cutback2024 <- geometry(pasture_cutback2024_file);
		pasture_cutback2025 <- geometry(pasture_cutback2025_file);
		pasture_polygon <- pasture_cutback2020 + pasture_cutback2021 + pasture_cutback2022 + pasture_cutback2023 + pasture_cutback2024 + pasture_cutback2025 + pasture_lower + pasture_hirschanger;
		vierkaser_cells <- grass overlapping(vierkaser_polygon);

		// Default cells of the property have shrubs which no biomass
		ask vierkaser_cells{
			landcover <- "shrubs";
			max_biomass <- 0.2;
		}
		// Overwirte shrub-free parts with other landcover qualities
		// note: every cell *overlapping* a pasture is assigned to it. The resulting rim of
		//       boundary cells is what keeps the separate pastures connected for
		//       "goto ... on: pasture_cells" - a stricter rule breaks the lead cow's routes
		ask (grass overlapping pasture_hirschanger) {
			landcover <- "hirschanger";
			max_biomass <- 4.0;
		}
		ask (grass overlapping pasture_lower) {
			landcover <- "lower_pasture";
			max_biomass <- 6.0;
		}
		ask (grass overlapping pasture_cutback2020) {
			landcover<-"cutback2020";
			max_biomass <- 7.0;
		}
		ask (grass overlapping pasture_cutback2021) {
			landcover<-"cutback2021";
			max_biomass <- 6.0;
		}
		ask (grass overlapping pasture_cutback2022) {
			landcover<-"cutback2022";
			max_biomass <- 7.0;
		}
		ask (grass overlapping pasture_cutback2023) {
			landcover<-"cutback2023";
			max_biomass <- 5.0;
		}
		ask (grass overlapping pasture_cutback2024) {
			landcover<-"cutback2024";
			max_biomass <- 6.0;
		}
		ask (grass overlapping pasture_cutback2025) {
			landcover<-"cutback2025";
			max_biomass <- 6.0;
		}

		// cells that overlap a pasture but do not lie completely inside it: the rims and the
		// connecting stretches between the pastures. Cows walk through them, they hardly graze
		// there - so they carry only 40% of the forage of a cell in the interior
		ask ((grass overlapping pasture_polygon) - (grass inside pasture_polygon)) {
			max_biomass <- max_biomass * 0.4;
		}

		ask vierkaser_cells {
			biomass <- max_biomass;
			color <- rgb([0, biomass * 15, 0]);	
		}

		pasture_cells <- vierkaser_cells where (each.landcover != "shrubs");

		cells_hirschanger <- pasture_cells where (each.landcover = "hirschanger");
		cells_lower       <- pasture_cells where (each.landcover = "lower_pasture");
		cells_schoenkopf  <- pasture_cells where (each.landcover = "cutback2023");
		cells_cutbacks    <- pasture_cells where (each.landcover in ["cutback2020", "cutback2021", "cutback2022", "cutback2024", "cutback2025"]);

		create cows number:no_of_dry_cows {
			location <- any_location_in(pasture_lower);
			life_stage <- "dry_cow";
			daily_requirement <- 12.0;
			icon_size <- int(daily_requirement) * 2;
			icon_colour <- #red;
		}
		create cows number:no_of_suckler_cows  {
			location <- any_location_in(pasture_lower);
			life_stage <- "suckler_cow";
			daily_requirement <- 16.0;
			icon_size <- int(daily_requirement) * 2;
			icon_colour <- #red;			
		}
		create cows number:no_of_weaned_calves  {
			location <- any_location_in(pasture_lower);
			life_stage <- "weaned_calf";
			daily_requirement <- 8.0;
			icon_size <- int(daily_requirement) * 2;
			icon_colour <- #orange;			
		}
		create cows number:no_of_calves  {
			location <- any_location_in(pasture_lower);
			life_stage <- "calf";
			daily_requirement <- 5.0;
			icon_size <- int(daily_requirement) * 2;
			icon_colour <- #yellow;			
		}
		
		//lead cows should only be cows with: life_stage = "dry cow"
		lead_cow <- one_of (cows where (each.life_stage = "dry_cow"));
		ask lead_cow {
			target_pasture <- one_of (pasture_cells where (each.biomass > 3 and (location distance_to each.location) > 200#m));
		}
		// load GPS-matched export cycle lists
		hansel_export_cycles <- (matrix(hansel_cycles_file) column_at 0) collect int(each);
		susi_export_cycles   <- (matrix(susi_cycles_file)   column_at 0) collect int(each);

		// pick two distinct random cows as the validation animals
		Hansel_sim <- one_of(cows);
		Susi_sim   <- one_of(cows - [Hansel_sim]);

		// pick a fresh file name for this run and write the header row
		hansel_out <- new_result_file("../results/Hansel_sim_locations");
		susi_out   <- new_result_file("../results/Susi_sim_locations");
		write "writing results to " + hansel_out + " and " + susi_out;

		save ["date", "x", "y"] to: hansel_out format: "csv" rewrite: true header: false;
		save ["date", "x", "y"] to: susi_out   format: "csv" rewrite: true header: false;
	}
	
	reflex movingHerd {

		//>> FIX error 3 (UML step 1): the lead cow measures her displacement ONCE per cycle,
		//>> before any cow moves. It is her movement during the whole previous cycle, so all
		//>> followers decide on the same value (reaction lag of exactly one cycle).
		//>> Before: measured inside the shuffled loop below, after her trip, so followers whose
		//>> turn came before her read the old value and followers after her the new one.
		ask lead_cow {
			// how far did the lead cow move? this displacement is the only travel cue the followers get
			if previous_location = nil {
				last_displacement <- 0.0;
			}
			else {
				last_displacement <- previous_location distance_to location;
			}
			previous_location <- location;
		}

		//>> FIX error 3 (UML step 2): the followers decide whether to travel, and travel,
		//>> BEFORE flocking. Before: "do travel" was called in the shuffled loop below,
		//>> after flocking and following.
		ask shuffle(cows - lead_cow) {
			// followers react to the lead cow's displacement
			do travel;
		}

		//>> FIX error 2: the grass cell is no longer chosen here, at the start of the cycle.
		//>> Before (wrong order - the cow chose her cell before flocking, following and travelling):
		// // every cow first looks around, then all of them move
		// ask shuffle(cows) { do choose_grass; }
		//>> Now choose_grass is called in the last loop, straight before move_to_grass (see below).

		ask shuffle(cows) { do flock; }
		ask (cows - lead_cow) { do following; }

		ask shuffle(cows)  {
			if self = lead_cow {
				if look_for_new_pasture = true and max(flockmates collect (self distance_to each)) < 0.5 * vision {
					do goto_other_pasture;
				}
				//>> FIX error 3: the displacement measurement was here - moved to the start of
				//>> movingHerd (see above). Before:
				// // how far did the lead cow move? this displacement is the only travel cue the followers get
				// if previous_location = nil {
				// 	last_displacement <- 0.0;
				// }
				// else {
				// 	last_displacement <- previous_location distance_to location;
				// }
				// previous_location <- location;
			}
			//>> FIX error 3: the followers' travel was here - moved before flocking (see above).
			//>> In this loop only the lead cow makes a trip (conceptual design, step 5). Before:
			// else {
			// 	// followers react to the lead cow's displacement
			// 	do travel;
			// }
			// travelling and grazing are overlaid: whoever travelled above still grazes on the way
			//>> FIX error 2: choose the best grass AFTER all moves (flock, follow, travel, trip),
			//>> from where the cow is now - as in the UML box "move to best grass" and step 5 of the
			//>> conceptual design. This also overwrites the cell set in goto_other_pasture, so the
			//>> lead cow no longer walks back to where her trip started.
			do choose_grass;
			do move_to_grass;
		}
		ask shuffle(cows) { do graze; }
	}

	//>> DEBUG error 3: once per cycle, after movingHerd (where the followers read the lead
	//>> cow's displacement), count the cycle if the followers read more than one value.
	reflex count_error3 {
		if length(remove_duplicates((cows - lead_cow) collect each.seen_displacement)) > 1 {
			cycles_with_different_values <- cycles_with_different_values + 1;
		}
	}

	//>> DEBUG error 2: once per cycle, after movingHerd (all moves and grazing are done),
	//>> update the counters for the error 2 monitor.
	reflex count_error2 {
		//>> cows on the pasture (branch A) that have a grazed cell
		list<cows> on_pasture <- cows where (each.grazed_grass != nil and !each.grazing_from_outside);
		//>> their distances to the centre of their grazed cell
		list<float> distances <- on_pasture collect (each.location distance_to each.grazed_grass.location);
		error2_on_pasture_cases <- error2_on_pasture_cases + length(on_pasture);
		//>> more than 3.54 m (half the diagonal of a 5 m cell) = she is not on her cell
		error2_away_cases <- error2_away_cases + length(distances where (each > 3.54));
		//>> DEBUG error 2: count the cycle for each cow on the pasture that is not on her cell
		ask on_pasture where ((each.location distance_to each.grazed_grass.location) > 3.54) {
			away_count <- away_count + 1;
		}
	}

	reflex update_biomass {
		ask pasture_cells {
			if biomass < max_biomass {
				//regrowth of 1 unit in 7 days
				//>> FIX (further observation, not one of the 3 errors): regrowth is capped at
				//>> max_biomass ("up to max biomass" in the UML and the parameter table).
				//>> Before: "biomass <- biomass + 1/(24*4*7);" could exceed max_biomass by up to 1/672.
				biomass <- min(max_biomass, biomass + 1/(24*4*7));  // biomass growth every time step
				//only cells that actually changed need a new colour - grazed cells are recoloured in graze
				color <- rgb([0, biomass * 15, 0]);
			}
		}
		
		ask cows {
			energy <- energy - 1.5;
		}
	}
	// export tracked cow locations at GPS-matched cycles only
	reflex export_validation {
		if hansel_idx < length(hansel_export_cycles) and hansel_export_cycles[hansel_idx] = cycle {
			ask Hansel_sim {
				point p <- CRS_transform(location, "EPSG:31258");
				save [string(current_date, "yyyy-MM-dd HH:mm:ss"), p.x, p.y]
					to: hansel_out format: "csv" rewrite: false header: false;
			}
			hansel_idx <- hansel_idx + 1;
		}
		if susi_idx < length(susi_export_cycles) and susi_export_cycles[susi_idx] = cycle {
			ask Susi_sim {
				point p <- CRS_transform(location, "EPSG:31258");
				save [string(current_date, "yyyy-MM-dd HH:mm:ss"), p.x, p.y]
					to: susi_out format: "csv" rewrite: false header: false;
			}
			susi_idx <- susi_idx + 1;
		}
	}

	// stop after the full study period (2025-09-07 11:00)
	reflex stop when: cycle >= 8936 {
		do pause;
	}	
}

species cows skills: [moving] schedules: shuffle(cows) {
	
	float daily_requirement;
	string life_stage;
	geometry action_area;
	geometry perception_area;
	//the cell that the cow grazes on at a particular time step
	grass grazed_grass ;
	//energy is gained by feeding grass, and lost by metabolism every time step
	float energy <- 80.0;
	int icon_size;
	rgb icon_colour;
	bool look_for_new_pasture <- false;
	grass target_pasture ;

	// travelling variables (previous_location and last_displacement are only maintained for the lead cow)
	point previous_location;   // where she was when her displacement was last measured
	float last_displacement;   // how far she moved - this is what the others can see
	bool travelling <- false;  // am I travelling with the herd right now?
	//>> DEBUG error 2: true if, in this cycle, move_to_grass sent the cow towards the nearest
	//>> pasture cell (branch B: in the shrubs or on the edge) instead of to her grazed cell.
	//>> Such cows are allowed to graze a cell they do not stand on (conceptual design, step 5).
	bool grazing_from_outside <- false;
	//>> DEBUG error 3: the lead cow's displacement as this follower read it in this cycle
	//>> (set in action travel). All followers should read the same value.
	float seen_displacement <- 0.0;
	//>> CHECK error 2: where the cow started her grazing walk in branch A of move_to_grass
	//>> (set there, before the move). Recorded for checking only: it is not used in any chart,
	//>> monitor or other part of the model and has no effect on the results.
	point grazing_start;
	//>> DEBUG error 2: number of cycles so far in which this cow was on the pasture (branch A)
	//>> and still did NOT stand on her grazed cell (updated in reflex count_error2).
	//>> Shown per cow in the display error2_per_cow.
	int away_count <- 0;

	// flocking variables
	list<cows> flockmates ; 	    
	cows nearest_neighbour;	
	int avg_head;
	int avg_twds_mates ;
	float flocking_heading; // heading at the end of the flocking move
	point destination -> location + {speed * cos(heading), speed * sin(heading)}; //needed to compute headings in the flocking algorithm (replaces the deprecated built-in statement)

//*********FLOCKING***************

	//hungry lead cows that do not already go elsewhere: they checkthe grass quality - if it's bad they go elsewhere
	reflex check_grass_quality when: self = lead_cow and look_for_new_pasture = false {
		//I sense the grass over a wider area than the one I can walk to while grazing
		perception_area <- circle(perception_radius);
		list<grass> in_sight <- pasture_cells overlapping perception_area;
		float grass_quality <- mean(in_sight collect each.biomass) ;

		if grass_quality < grass_quality_threshold {
			write "hungry, I go elsewhere - the grass is bad here: " + grass_quality;
			look_for_new_pasture <- true;
			icon_colour <- #magenta;
			//target_pasture <- one_of (shuffle(pasture_cells) where (each.max_biomass > 3 and (location distance_to each.location) > min_travel_distance));
			//I head for the best grass I know of, as long as it is far enough away to be worth the walk
			target_pasture <- (pasture_cells where ((location distance_to each.location) > min_travel_distance)) with_max_of each.biomass;
			current_path   <- nil;
			// DEBUG
			if pause_on_travel {
				write "cycle " + cycle + ": lead cow decides to leave. Distance of the others to her (m): "
					+ ((cows - self) collect int(self distance_to each));
				ask world { do pause; }
			}
		}
	}
	
	// flocking movement
	action flock {
		//write "I am flocking";
		// in case all flocking parameters are zero wander randomly  	
		if (max_separate_turn = 0 and max_cohere_turn = 0 and max_align_turn = 0 ) {
			do wander amplitude: cow_amplitude; // bounds:vierkaser_polygon;
		}
		// otherwise compute the heading for the next timestep in accordance to my flockmates
		else {
			// search for flockmates
			do find_flockmates ;
			// turn my heading to flock, if there are other agents in vision 
			if (not empty (flockmates)) {
				do find_nearest_neighbour;
				// the separate behaviour only relates to the nearest neighbour (adopted from NetLogo, which reflects also Hemelrijk & Hildenbrandt 2015)
				if (distance_to (self, nearest_neighbour) < min_separation) {
					do separate;
				}
				else {
					do align;
					do cohere;
				}
				// move forward in the new direction
				do move speed: cow_speed * speed_weight_flocking; // bounds:vierkaser_polygon;
				// move back, if cow would leave the property
				if (location overlaps vierkaser_polygon) = false {
					heading <- self towards (pasture_cells closest_to(self));
					do move speed: cow_speed * speed_weight_flocking;
				}
			}
			// wander randomly, if there are no other agents in vision
			else {
				do wander amplitude: 120.0 speed: cow_speed * speed_weight_flocking;// bounds:vierkaser_polygon;
			}
		}			
	}		
	
	//flockmates are defined spatially, within a buffer of vision
	action find_flockmates {
        flockmates <- ((cows overlapping (circle(vision))) - self);
	}
	
	//find nearest neighbour
	action find_nearest_neighbour {
        nearest_neighbour <- flockmates with_min_of(distance_to (self.location, each.location)); 
	}		
	
    // separate from the nearest neighbour of flockmates
    action separate  {
    	do turn_away (int(nearest_neighbour towards self), max_separate_turn);
    }

    //Reflex to align the boid with the other boids in the range
    action align  {
    	avg_head <- avg_mate_heading () ;
        do turn_towards (avg_head, max_align_turn);
    }

    //Reflex to apply the cohesion of the boids group in the range of the agent
    action cohere  {
		avg_twds_mates <- avg_heading_towards_mates ();
		do turn_towards (avg_twds_mates, max_cohere_turn); 
    }
    
    //compute the mean vector of headings of my flockmates
    int avg_mate_heading {
		list<cows> flockmates_insideShape <- flockmates where (each.destination != nil);
		float x_component <- sum (flockmates_insideShape collect (each.destination.x - each.location.x));
		float y_component <- sum (flockmates_insideShape collect (each.destination.y - each.location.y));
		//if the flockmates vector is null, return my own, current heading
		if (x_component = 0 and y_component = 0) {
			return int(heading);
		}
		//else compute average heading of vector  		
		else {
			// note: 0-heading direction in GAMA is east instead of north! -> thus +90
			return int(-1 * atan2 (x_component, y_component) + 90);
		}	
    }  

    //compute the mean direction from me towards flockmates	    
    int avg_heading_towards_mates {
    	float x_component <- mean (flockmates collect (cos (towards(self.location, each.location))));
    	float y_component <- mean (flockmates collect (sin (towards(self.location, each.location))));
    	//if the flockmates vector is null, return my own, current heading
    	if (x_component = 0 and y_component = 0) {
    		return int(heading);
    	}
		//else compute average direction towards flockmates
    	else {
    		// note: 0-heading direction in GAMA is east instead of north! -> thus +90
    		return int(-1 * atan2 (x_component, y_component) + 90);	
    	}
    } 	    
    
    // cohere
    action turn_towards (int new_heading, int max_turn) {
		int subtract_headings <- int(new_heading - heading);
		if (subtract_headings < -180) {subtract_headings <- subtract_headings + 360;}
		if (subtract_headings > 180) {subtract_headings <- subtract_headings - 360;}
    	do turn_at_most ((subtract_headings), max_turn);
    }

	// separate
    action turn_away (int new_heading, int max_turn) {
		int subtract_headings <- int(heading - new_heading);
		if (subtract_headings < -180) {subtract_headings <- subtract_headings + 360;}
		if (subtract_headings > 180) {subtract_headings <- subtract_headings - 360;}
    	do turn_at_most ((-1 * subtract_headings), max_turn);
    }
    
    // align
    action turn_at_most (int turn, int max_turn) {
    	if abs (turn) > max_turn {
    		if turn > 0 {
    			//right turn
    			heading <- heading + max_turn;
    		}
    		else {
    			//left turn
    			heading <- heading - max_turn;
    		}
    	}
    	else {
    		heading <- heading + turn;
    	} 
    }
    
	//each cow looks for the spot within reach that has the highest biomass
	action choose_grass {
		float reach <- cow_speed * step * speed_weight_grazing;
		action_area <- circle(reach);
		//only cells the cow can reach in this cycle: the cell centre lies within her reach
		grazed_grass <- ((pasture_cells overlapping action_area) where (location distance_to each.location <= reach)) with_max_of each.biomass;
	}

	//after flocking each cow moves to the spot it has chosen
	action move_to_grass {
		//write "I am looking for grass";
		flocking_heading <- heading;
		if (pasture_polygon covers location) and grazed_grass != nil {
			//I am on the grass: I walk to the best bite within reach and stop there
			//>> CHECK error 2: remember where the grazing walk starts (only recorded, no effect)
			grazing_start <- location;
			do move heading: (self towards grazed_grass) speed: min(cow_speed * speed_weight_grazing, (location distance_to grazed_grass.location) / step) bounds:pasture_polygon;
			heading <- flocking_heading;
			//>> DEBUG error 2: branch A - the cow should end up on her grazed cell
			grazing_from_outside <- false;
		}
		else {
			//>> DEBUG error 2: branch B - the cow walks to the nearest pasture cell instead
			grazing_from_outside <- true;
			//I am in the shrubs, or there is nothing to eat within reach: I head back to the nearest grass
			do move heading: self towards (pasture_cells closest_to(self)) speed: cow_speed * speed_weight_grazing ;
		}
	}	
	
	action goto_other_pasture {
		//eat whatever is here
		grazed_grass <- first(pasture_cells overlapping self);
		do goto target: target_pasture speed: cow_speed * speed_weight_leading on: pasture_cells ;
		if self distance_to target_pasture < 20 {
			write "arrived at new pasture";
			look_for_new_pasture <- false;
			icon_colour <- #red;
			// DEBUG
			if pause_on_travel {
				write "cycle " + cycle + ": lead cow arrived. Distance of the others to her (m): "
					+ ((cows - self) collect int(self distance_to each));
				ask world { do pause; }
			}
		}
	}    
    
	// travel with the herd: fires when the lead cow is seen moving fast
	action travel {
		//>> DEBUG error 3: remember which displacement value this follower read
		seen_displacement <- lead_cow.last_displacement;
		if lead_cow.last_displacement > travel_threshold {
			travelling <- true;
			// follow her along the grass: the followers see where she is, not where she is going
			do goto target: lead_cow on: pasture_cells speed: cow_speed * speed_weight_travelling;
		}
		else {
			travelling <- false;
		}
	}

    action following {
    	do move heading: self towards lead_cow speed: cow_speed * speed_weight_following;
    }
    
   	//graze grass within reach
	action graze {
		// if there is grass on the spot
		if grazed_grass != nil {
			ask grazed_grass {
				// that has some minimum biomass
				if biomass >= 1 {
					biomass <- biomass - 1 ;
					//enjoy the food
					ask myself {energy <- energy + 2;}
					//recolour the cell
					color <- rgb([0, biomass * 15, 0]);
				}
			}
		}
	}
		
	//viz of cow agent	
	aspect base {
		// travelling cows turn blue, so the wave through the herd is visible
		if travelling {
			draw circle (5) color: #blue size: icon_size;
		}
		else {
			draw circle (5) color: icon_colour size: icon_size;
		}
	}
	aspect cow_3d{
		pair<float,point> r0 <-  -90::{1,0,0};	
		pair<float,point> pitch <-  0 ::{1,0,0}; 
		pair<float,point> roll <- 0 ::{0,1,0}; 
		pair<float,point> yaw <- heading::{0,0,1}; 
		draw obj_file("../includes/cow.obj", rotation_composition(r0,pitch,roll,yaw)) at: location + {0,0,3} size: icon_size color: icon_colour; //		
		//draw string(energy with_precision 2) size: 3 color: #black ;
		
	}	
 	aspect action_neighbourhood {
		draw action_area color: #orange ; 
 	}	
 	aspect vision_neighbourhood {
		draw perception_area color: #yellow ;
 	}

	//viz of the lead cow's navigation: where it wants to go, and how
	aspect navigation {
		if self = lead_cow and look_for_new_pasture and target_pasture != nil {
			// fixed-size marker at the target cell, hollow so the grass stays visible
			draw triangle(15) at: target_pasture.location border: #magenta width:1;
			// the actual route computed by goto ... on: pasture_cells
			if current_path != nil {
				draw current_path.shape color: #magenta width: 3;
			}
		}
	}

	//>> DEBUG error 2: marks every cow that does NOT stand on the cell she grazed in this cycle
	//>> (more than 3.54 m from its centre). Cows on their cell are not marked.
	//>> Red = she was on the pasture (branch A of move_to_grass) -> an error 2 case.
	//>> Grey = she was outside the pasture (branch B) -> allowed by the conceptual design.
	aspect grazing_check {
		if grazed_grass != nil and (location distance_to grazed_grass.location) > 3.54 {
			//>> colour by the branch of move_to_grass
			rgb mark_colour <- grazing_from_outside ? #gray : #red;
			//>> ring around the cow
			draw circle(6) at: location wireframe: true border: mark_colour width: 2;
			//>> thin line from the cow to the centre of her grazed cell
			draw line([location, grazed_grass.location]) color: mark_colour width: 1;
			//>> her name, to match the map with the bar chart error2_per_cow
			draw name at: location + {7, 7} color: mark_colour font: font("Helvetica", 10, #plain);
		}
	}
}


/* Build a Cellular Automaton (CA) labelled "pasture"
 * with the dimensions of 5 by 5 meters */
grid grass cell_width:5#m cell_height:5#m neighbors:8 {
	float biomass;
	float max_biomass;
	string landcover;
}

//run the simulation
experiment Simulation type:gui {
    parameter "Flocking weight" var: speed_weight_flocking <- 0.35 min: 0.0 max: 1.0;
    parameter "Grazing weight" var: speed_weight_grazing <- 0.55 min: 0.0 max: 1.0;
    parameter "Following weight" var: speed_weight_following <- 0.10 min: 0.0 max: 1.0;
    parameter "Leading weight" var: speed_weight_leading <- 3.0 min: 0.0 max: 10.0;
    parameter "Travelling weight" var: speed_weight_travelling <- 3.0 min: 0.0 max: 10.0;
    parameter "DEBUG: pause when the lead cow leaves / arrives" var: pause_on_travel;
    //>> ADDED: checkbox to show or hide the pasture outlines and their legend on the map.
    parameter "Show pasture boundaries" var: show_pasture_boundaries;

	output {
		// DEBUG: with pause_on_travel the map is redrawn every cycle, so you can step through a trip
		display VierkaserMap type: opengl refresh: pause_on_travel or every(10#cycles) {

			grid grass ;

			//grid my_dem elevation: true triangulation: true;
			species cows aspect:base refresh:true ;
			species cows aspect: navigation refresh: true ;
			//>> DEBUG error 2: rings, lines and names for cows not standing on their grazed cell
			species cows aspect: grazing_check refresh: true ;

			//>> ADDED: outlines of the four pasture groups, in the same colours as the
			//>> "mean biomass per pasture" chart. "wireframe: true" draws only the outline, not
			//>> the filled polygon, so the grass underneath stays visible. "visible:" hides the
			//>> layer when the "Show pasture boundaries" checkbox is off.
			graphics "pasture boundaries" visible: show_pasture_boundaries {
				//>> Hirschanger: orange.
				draw pasture_hirschanger wireframe: true color: #orange border: #orange width: 2;
				//>> Lower pasture: blue.
				draw pasture_lower wireframe: true color: #dodgerblue border: #dodgerblue width: 2;
				//>> Schoenkopf (cutback 2023): red.
				draw pasture_cutback2023 wireframe: true color: #red border: #red width: 2;
				//>> Other cutbacks (2020, 2021, 2022, 2024, 2025): all green, as in the chart.
				draw pasture_cutback2020 wireframe: true color: #green border: #green width: 2;
				draw pasture_cutback2021 wireframe: true color: #green border: #green width: 2;
				draw pasture_cutback2022 wireframe: true color: #green border: #green width: 2;
				draw pasture_cutback2024 wireframe: true color: #green border: #green width: 2;
				draw pasture_cutback2025 wireframe: true color: #green border: #green width: 2;
			}

			//>> ADDED: legend for the pasture outlines, a semi-transparent black box in the
			//>> top-left corner of the map. Hidden together with the outlines.
			overlay position: {5 #px, 5 #px} size: {180 #px, 100 #px}
				background: #black transparency: 0.4 visible: show_pasture_boundaries {
				//>> One short coloured line plus the name for each pasture group, 20 px apart.
				draw line([{10 #px, 20 #px}, {35 #px, 20 #px}]) color: #orange width: 3;
				draw "Hirschanger" at: {45 #px, 25 #px} color: #white font: font("Helvetica", 12, #plain);
				draw line([{10 #px, 40 #px}, {35 #px, 40 #px}]) color: #dodgerblue width: 3;
				draw "lower pasture" at: {45 #px, 45 #px} color: #white font: font("Helvetica", 12, #plain);
				draw line([{10 #px, 60 #px}, {35 #px, 60 #px}]) color: #red width: 3;
				draw "Schoenkopf 2023" at: {45 #px, 65 #px} color: #white font: font("Helvetica", 12, #plain);
				draw line([{10 #px, 80 #px}, {35 #px, 80 #px}]) color: #green width: 3;
				draw "other cutbacks" at: {45 #px, 85 #px} color: #white font: font("Helvetica", 12, #plain);
			}
//			species cows aspect:action_neighbourhood refresh:true transparency:0.5;
//			species cows aspect:vision_neighbourhood refresh:true transparency:0.5;	
		}
			
		display charts type:2d refresh: every(10#cycles) {
			chart "energy" type: series position:{0,0} size:{1,0.5} {
				data "lead cow" value: lead_cow.energy color: #magenta thickness: 4.0 marker: false;
				data "cow1" value:  cows[0].energy color:#lightblue marker_shape: marker_empty ;
				data "cow2" value:  cows[1].energy color:#lightseagreen marker_shape: marker_empty ;
				data "cow3" value:  cows[2].energy color:#aquamarine marker_shape: marker_empty ;
				data "cow4" value:  cows[3].energy color:#skyblue marker_shape: marker_empty;
				data "cow5" value:  cows[4].energy color:#lightgreen marker_shape: marker_empty;
				data "cow6" value:  cows[5].energy color:#cornflowerblue marker_shape: marker_empty;
				data "cow7" value:  cows[6].energy color:#silver marker_shape: marker_empty;
				data "cow8" value:  cows[7].energy color:#plum marker_shape: marker_empty;
				data "cow9" value:  cows[8].energy color:#violet marker_shape: marker_empty;
				data "cow10" value:  cows[9].energy color:#burlywood marker_shape: marker_empty;
			}			
			chart "mean biomass per pasture" type: series position:{0,0.5} size:{1,0.5} {
				data "Hirschanger"     value: mean(cells_hirschanger collect each.biomass) color: #orange;
				data "lower pasture"   value: mean(cells_lower collect each.biomass) color: #dodgerblue;
				data "Schoenkopf 2023" value: mean(cells_schoenkopf collect each.biomass) color: #red;
				data "other cutbacks"  value: mean(cells_cutbacks collect each.biomass) color: #green;
			}
			//OBSERVATION widget: clock
			overlay 
				position: {5 #px, 5 #px} size: {220 #px, 40 #px}
           		background: #black transparency: 0.4 {
       				draw string(starting_date + step*cycle, "dd MMM yyyy") at: {12 #px, 26 #px}
           			color: #white font: font("Helvetica", 14, #bold);
           		}
		}

		//>> DEBUG error 2: how many cows do NOT stand on the cell they grazed in this cycle.
		//>> Correct model: every cow walks to her chosen cell and stands on it -> 0.
		//>> With error 2 the cell was chosen before the cow moved, so she often does not reach it.
		//>> Redrawn every cycle, so no cycle is missed (the "charts" display only every 10th).
		display error2 type:2d refresh: every(1#cycles) {
			chart "cows not standing on their grazed cell" type: series
				x_label: "cycle" y_label: "number of cows" {
				//>> A cow counts if her distance to the centre of her grazed cell is more than
				//>> 3.54 m (half the diagonal of a 5 m x 5 m cell, i.e. she is outside the cell).
				//>> Cows without a grazed cell are not counted.
				//>> Red = error 2: cows that were ON the pasture (branch A of move_to_grass) and
				//>> still do not stand on their grazed cell. Correct model: 0.
				data "On Pasture" value: cows count (
					(each.grazed_grass != nil and !each.grazing_from_outside)
					? ((each.location distance_to each.grazed_grass.location) > 3.54) : false)
					color: #red marker: false;
				//>> Grey = allowed by the design: cows in the shrubs or on the edge (branch B), which
				//>> walk to the nearest pasture cell but graze the best cell within their reach.
				data "Outside Pasture" value: cows count (
					(each.grazed_grass != nil and each.grazing_from_outside)
					? ((each.location distance_to each.grazed_grass.location) > 3.54) : false)
					color: #gray marker: false;
			}
		}

		//>> DEBUG error 2: one bar per cow - in how many cycles so far she was on the pasture
		//>> (branch A of move_to_grass) and still did NOT stand on her grazed cell (away_count).
		//>> Shows WHICH cows cause the remaining red values in the error2 chart.
		//>> The lead cow is marked "(lead)" and drawn in magenta, the followers in red.
		display error2_per_cow type:2d refresh: every(1#cycles) {
			chart "cycles on pasture but away from grazed cell, per cow" type: histogram
				x_label: "cow" y_label: "number of cycles" {
				//>> bar labels Cow1, Cow2, ... (agent index + 1, so cows0 becomes Cow1)
				datalist legend: (cows collect ((each = lead_cow) ? ("Cow" + (each.index + 1) + " (lead)") : ("Cow" + (each.index + 1))))
					value: (cows collect each.away_count)
					color: (cows collect ((each = lead_cow) ? #magenta : #red));
			}
		}

		//>> DEBUG error 3: monitors (shown in the "Monitors" view).
		//>> Current value: how many different displacement values the followers read in this
		//>> cycle (correct model: 1).
		monitor "Error 3: Different Values in this cycle" value: length(remove_duplicates((cows - lead_cow) collect each.seen_displacement));
		//>> Running count: in how many cycles so far the followers read more than one value
		//>> (correct model: 0).
		monitor "Error 3: Cycles with different values" value: cycles_with_different_values;

		//>> DEBUG error 2: monitors (shown in the "Monitors" view).
		//>> Share (%) of all cases so far in which a cow on the pasture did NOT stand on her
		//>> grazed cell (correct model: about 0 %).
		monitor "Error 2: Share of cows away from grazed cell (on pasture) in %" value: (error2_on_pasture_cases = 0) ? 0.0
			: (100 * error2_away_cases / error2_on_pasture_cases) with_precision 1;


		//monitor "Days" value: days;
		//monitor "Hour" value: counter;		
	}
}

