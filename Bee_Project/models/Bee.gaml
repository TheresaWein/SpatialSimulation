/**
* Name: Bee
* A bee environment in which wildbees move randomly.
* Author: TheresaWein
* Tags: bee, wildbee, random movement
*/

model Bee

/* Global species: defines the environment (world) and creates the initial agents */
global {
	/* Size of the environment: a square of 4000 m x 4000 m */
	geometry shape <- square(4000 #m);

	/* Duration of one simulation step (cycle): 1 minute */
	float step <- 1 #minute;

	/* Calendar date and time of the simulation start: 20 April, 06:00 (sunrise);
	   used for the date and clock in the legend */
	date starting_date <- date([2025, 4, 20, 6, 0, 0]);

	/* Current simulation day: day 1 = 20 April, increases by 1 at every midnight;
	   the 6 h are added because the simulation starts at 06:00 */
	int current_day <- 1 update: int((time + 6 #h) / #day) + 1;

	/* Daytime flag: true from 06:00 to 17:59, false at night (18:00 to 05:59) */
	bool is_daytime <- true update: current_date.hour >= 6 and current_date.hour < 18;

	/* Number of wild bee nests, placed at random locations in the landscape */
	int nb_wildbee_nests <- 86;

	/* Number of wildbees that live in (and start from) each wild bee nest */
	int nb_wildbees_per_nest <- 1;

	/* Number of honey bees that live in (and start from) the central hive */
	int nb_honeybees <- 200;

	/* Share of the honey bees that are scouts (the others are workers): 10 % */
	float scout_share <- 0.1;

	/* ---------- Scenario ---------- */

	/* Landscape scenario: "biodiversity" (random patches of 21 species) or
	   "agriculture" (rape fields with flower strips); chosen as experiment parameter */
	string scenario <- "biodiversity" among: ["biodiversity", "agriculture"];

	/* ---------- Plant table (file depends on the scenario) ---------- */

	/* Name of each plant species, by species id */
	map<int, string> species_name;

	/* Type of each plant species (e.g. flower, fruit tree, monoculture), by species id */
	map<int, string> species_type;

	/* Nectar per cell of each plant species in mL, by species id */
	map<int, float> species_nectar;

	/* Number of flowers per cell of each plant species (flowers_per_cell), by species id;
	   used for the mean nectar per flower in the chart */
	map<int, int> species_flowers;

	/* First flowering day of each plant species (day 1 = 20 April), by species id */
	map<int, int> species_start_day;

	/* Last flowering day of each plant species (day 1 = 20 April), by species id */
	map<int, int> species_end_day;

	/* Hour from which each plant species secretes nectar (e.g. 8 = 08:00), by species id */
	map<int, int> species_nectar_start_hour;

	/* Hour until which each plant species secretes nectar (e.g. 14 = until 14:00), by species id */
	map<int, int> species_nectar_end_hour;

	/* Nectar secretion (regrowth) per cell of each plant species, in µL per hour, by species id */
	map<int, float> species_regrowth;

	/* Earliest secretion start hour of all species with nectar regrowth; before it,
	   the nectar regrowth loop is skipped (set when reading the plant table) */
	int earliest_secretion_hour <- 24;

	/* Latest secretion end hour of all species with nectar regrowth; from it on,
	   the nectar regrowth loop is skipped (set when reading the plant table) */
	int latest_secretion_hour <- 0;

	/* ---------- Pollination ---------- */

	/* Number of pollination events (pollinated flowers) of each plant species by honey bees */
	map<int, int> pollinations_by_honeybees;

	/* Number of pollination events (pollinated flowers) of each plant species by wildbees */
	map<int, int> pollinations_by_wildbees;

	/* Current nectar of each plant species summed over all its cells, in µL, by species id;
	   kept as a running total (adjusted wherever the nectar field changes) so the chart
	   does not need to add up all cells every cycle */
	map<int, float> species_current_nectar;

	/* Display colour of each plant species, indexed by species id (position 0 = no plant).
	   The colours follow the real flower colour of each species; similar colours are shaded
	   so they stay distinguishable. The order must match the id column of the plant table */
	list<rgb> species_colors <- [
		rgb(150, 215, 110),	// 0  no plant: bright meadow green
		rgb(250, 205, 20),	// 1  dandelion: bright yellow
		rgb(195, 150, 205),	// 2  thyme: light purple
		rgb(250, 210, 220),	// 3  apple tree: white-pink
		rgb(255, 180, 200),	// 4  cherry tree: pink
		rgb(60, 105, 225),	// 5  cornflower: blue
		rgb(215, 70, 95),	// 6  raspberry shrub: light red
		rgb(175, 125, 225),	// 7  lilac: lilac
		rgb(240, 232, 190),	// 8  elderberry tree: cream
		rgb(255, 255, 255),	// 9  daisy: white
		rgb(225, 25, 25),	// 10 poppy: red
		rgb(240, 115, 165),	// 11 rose bush: pink
		rgb(230, 240, 225),	// 12 pear tree: greenish white
		rgb(250, 150, 170),	// 13 peach tree: salmon pink
		rgb(65, 140, 55),	// 14 basil: green
		rgb(250, 245, 165),	// 15 chamomile: white-yellow
		rgb(215, 195, 80),	// 16 sweet clove: ochre yellow
		rgb(195, 95, 130),	// 17 cranberry shrub: dark pink
		rgb(85, 65, 180),	// 18 hyazinth: blue-violet
		rgb(130, 85, 190),	// 19 lavender: purple
		rgb(195, 35, 120),	// 20 bee balm: magenta
		rgb(255, 230, 125),	// 21 primrose: pale yellow
		rgb(240, 235, 40)	// 22 rape: lemon yellow (agriculture monoculture)
	];

	/* Colour of the cells of a plant species outside its flowering period: a green slightly
	   darker than the no plant green (150, 215, 110) */
	rgb not_flowering_color <- rgb(120, 180, 85);

	/* Lowest and highest species id present in the plant field (set after the landscape
	   is built); the map palette covers exactly this range */
	int map_min_id;
	int map_max_id;

	/* Colours used for the plant map, one per species id from map_min_id to map_max_id,
	   because the palette is spread over the field's value range: the flower colour of
	   species that flower today, not_flowering_color for the others (updated daily) */
	list<rgb> map_colors;

	/* Ids shown in the legend: 0 (no plant) only if such cells exist, -1 (not flowering)
	   if a species of the plant table does not flower today, then the species that flower
	   today in id order (updated daily) */
	list<int> legend_ids;

	/* ---------- Landscape fields ---------- */

	/* Number of field cells per side: 800 cells x 5 m = 4000 m */
	int nb_cells <- 800;

	/* Side length of one field cell: 5 m */
	float cell_size <- 5 #m;

	/* Plant species of each cell: the species id from the table (0 = no plant) */
	field plant_species <- field(nb_cells, nb_cells, 0.0);

	/* Maximum nectar of each cell in mL (nectar_per_cell_mL of its species) */
	field max_nectar <- field(nb_cells, nb_cells, 0.0);

	/* Current nectar of each cell in mL */
	field nectar <- field(nb_cells, nb_cells, 0.0);

	/* Number of pollination events (pollinated flowers) of each cell, by all bees */
	field pollinations <- field(nb_cells, nb_cells, 0.0);

	/* Cells of each plant species, by species id; a cell is stored as one number
	   key = i * nb_cells + j (column i, row j) */
	map<int, list<int>> cells_of_species;

	/* Cells whose nectar is below their maximum and which regrow, stored per plant species
	   (species id -> cell keys as in cells_of_species); only these cells are updated by the
	   regrowth, and only for the species that secrete nectar at that hour, to keep the
	   simulation fast */
	map<int, map<int, bool>> depleted_cells_of_species;

	/* Interval of the nectar regrowth in minutes: every 60 min (at each full hour) the
	   depleted cells get the secretion of the next hour at once (saves time compared to
	   every cycle) */
	int regrowth_interval <- 60;

	/* Day for which the flowering start / end of the species was last applied to the cells */
	int last_flowering_update_day <- 1;

	/* ---------- Random plant patches ---------- */

	/* Number of circular plant patches placed at random in the landscape */
	int nb_patches <- 3000;

	/* Smallest patch radius */
	float patch_radius_min <- 10 #m;

	/* Largest patch radius */
	float patch_radius_max <- 50 #m;

	/* ---------- Agricultural landscape (agriculture scenario) ---------- */

	/* Side length of one square rape field: 500 m (8 x 8 = 64 fields) */
	float rape_field_size <- 500 #m;

	/* Strip width (in cells) used for the first build: 5 cells = 25 m */
	int strip_width_start <- 5;

	/* Target share of flower strip cells in the total area: 10 % */
	float strip_share_target <- 0.10;

	/* Accepted deviation from the target share: +/- 0.5 % (9.5 % to 10.5 %) */
	float strip_share_tolerance <- 0.005;

	/* Strip width (in cells) actually used after the share check */
	int strip_width;

	/* Actual share of flower strip cells in the total area after the share check */
	float strip_share;

	/* Initialisation: reads the plant table of the scenario, builds the landscape of the
	   scenario, prepares the map colours and legend, creates the honey bee hive in the
	   centre with its honey bees, and the wild bee nests at random locations with their
	   wildbees; every bee starts at its home */
	init {
		do read_plant_table;
		if (scenario = "biodiversity") {
			do create_plant_patches;
		} else {
			do create_agricultural_landscape;
		}
		do prepare_plant_cells;
		do prepare_map_legend;
		create honeybee_hive {
			location <- world.location;
			create honeybee number: nb_honeybees {
				home <- myself;
				location <- myself.location;
			}
		}
		ask int(nb_honeybees * scout_share) among honeybee {
			is_scout <- true;
		}
		create wildbee_nest number: nb_wildbee_nests {
			create wildbee number: nb_wildbees_per_nest {
				home <- myself;
				location <- myself.location;
			}
		}
	}

	/* Action read_plant_table: reads plants_<scenario>.csv (first row = header) and stores
	   name, type, flowers per cell, nectar per cell and flowering period of every species
	   in the maps,
	   using the id column as key */
	action read_plant_table {
		matrix data <- matrix(csv_file("../includes/plants_" + scenario + ".csv", ",", true));
		loop r from: 0 to: data.rows - 1 {
			int id <- int(data[0, r]);
			species_name[id] <- string(data[1, r]);
			species_type[id] <- string(data[2, r]);
			species_flowers[id] <- int(data[3, r]);
			species_nectar[id] <- float(data[6, r]);
			species_start_day[id] <- int(data[7, r]);
			species_end_day[id] <- int(data[8, r]);
			species_nectar_start_hour[id] <- int(data[9, r]);
			species_nectar_end_hour[id] <- int(data[10, r]);
			species_regrowth[id] <- float(data[12, r]);
			if (species_regrowth[id] > 0) {
				earliest_secretion_hour <- min(earliest_secretion_hour, species_nectar_start_hour[id]);
				latest_secretion_hour <- max(latest_secretion_hour, species_nectar_end_hour[id]);
			}
			pollinations_by_honeybees[id] <- 0;
			pollinations_by_wildbees[id] <- 0;
			species_current_nectar[id] <- 0.0;
			cells_of_species[id] <- [];
			depleted_cells_of_species[id] <- map<int, bool>([]);
		}
	}

	/* Action prepare_plant_cells: stores the cells of each species in cells_of_species and
	   sets the nectar of every cell whose species does not flower on day 1 to 0
	   (nectar is 0 outside the flowering period; species flowering on day 1 start full);
	   the remaining nectar of each cell is added to the running total of its species */
	action prepare_plant_cells {
		loop i from: 0 to: nb_cells - 1 {
			loop j from: 0 to: nb_cells - 1 {
				int sp <- int(plant_species[i, j]);
				if (sp > 0) {
					add i * nb_cells + j to: cells_of_species[sp];
					if (!is_flowering(sp)) {
						nectar[i, j] <- 0.0;
					}
					species_current_nectar[sp] <- species_current_nectar[sp] + nectar[i, j] * 1000.0;
				}
			}
		}
	}

	/* Reflex update_flowering: once per day (first cycle of a new day), species that start
	   flowering today get nectar 0 in all their cells and start to regrow; species whose
	   flowering ended yesterday get nectar 0 and stop regrowing (their running nectar total
	   is set to 0 and their depleted cells are cleared at once); then the map colours and the legend are updated to the
	   flowering species of the day */
	reflex update_flowering when: current_day != last_flowering_update_day {
		last_flowering_update_day <- current_day;
		list<int> starting <- species_name.keys where (species_start_day[each] = current_day);
		list<int> ending <- species_name.keys where (species_end_day[each] = current_day - 1);
		loop sp over: starting {
			species_current_nectar[sp] <- 0.0;
			loop key over: cells_of_species[sp] {
				nectar[key div nb_cells, key mod nb_cells] <- 0.0;
				if (max_nectar[key div nb_cells, key mod nb_cells] > 0) {
					add true at: key to: depleted_cells_of_species[sp];
				}
			}
		}
		loop sp over: ending {
			species_current_nectar[sp] <- 0.0;
			depleted_cells_of_species[sp] <- map<int, bool>([]);
			loop key over: cells_of_species[sp] {
				nectar[key div nb_cells, key mod nb_cells] <- 0.0;
			}
		}
		do update_map_colors;
	}

	/* Reflex regrow_nectar: during daytime, every regrowth_interval minutes (with 60: at
	   each full hour), first the species are selected that flower today, regrow nectar
	   and are within their nectar secretion hours; only their depleted cells are visited
	   (cells of all other species are skipped without being looked at). Each such cell
	   gains species_regrowth (µL per hour) * regrowth_interval, i.e. the secretion of the
	   next interval, up to its maximum nectar (the gain is also added to the running nectar
	   total of its species); cells that are full again leave the depleted list. No regrowth
	   at night (and not in the skipped night step); outside the secretion hours of all
	   species (before earliest_secretion_hour, from latest_secretion_hour on) the reflex
	   is skipped completely to save time */
	reflex regrow_nectar when: is_daytime and current_date.minute mod regrowth_interval = 0
			and current_date.hour >= earliest_secretion_hour and current_date.hour < latest_secretion_hour {
		int hour <- current_date.hour;
		list<int> secreting <- species_name.keys where (species_regrowth[each] > 0 and is_flowering(each)
			and hour >= species_nectar_start_hour[each] and hour < species_nectar_end_hour[each]
			and !empty(depleted_cells_of_species[each]));
		loop sp over: secreting {
			/* Regrowth of one cell of this species in this interval, in mL */
			float gain <- species_regrowth[sp] * (regrowth_interval / 60.0) / 1000.0;
			/* Total regrowth of this species in this interval, in mL */
			float species_gain <- 0.0;
			list<int> refilled <- [];
			loop key over: depleted_cells_of_species[sp].keys {
				int i <- key div nb_cells;
				int j <- key mod nb_cells;
				float n <- min(max_nectar[i, j], nectar[i, j] + gain);
				species_gain <- species_gain + (n - nectar[i, j]);
				nectar[i, j] <- n;
				if (n >= max_nectar[i, j]) {
					add key to: refilled;
				}
			}
			species_current_nectar[sp] <- species_current_nectar[sp] + species_gain * 1000.0;
			loop key over: refilled {
				remove key: key from: depleted_cells_of_species[sp];
			}
		}
	}

	/* Action create_plant_patches: places nb_patches circular patches with a random
	   centre, a random radius and a random species; every cell inside a patch gets the
	   species id, its maximum nectar, and its nectar set to the maximum (as in the UML).
	   Later patches overwrite earlier ones; cells outside all patches stay 0 (no plant) */
	action create_plant_patches {
		list<int> ids <- species_name.keys;
		loop times: nb_patches {
			int sp <- one_of(ids);
			float r <- rnd(patch_radius_min, patch_radius_max) / cell_size;
			int cx <- rnd(nb_cells - 1);
			int cy <- rnd(nb_cells - 1);
			loop i from: max(0, cx - int(r)) to: min(nb_cells - 1, cx + int(r)) {
				loop j from: max(0, cy - int(r)) to: min(nb_cells - 1, cy + int(r)) {
					if ((i - cx) ^ 2 + (j - cy) ^ 2 <= r ^ 2) {
						plant_species[i, j] <- float(sp);
						max_nectar[i, j] <- species_nectar[sp];
						nectar[i, j] <- species_nectar[sp];
					}
				}
			}
		}
	}

	/* Action create_agricultural_landscape: divides the world into square rape fields of
	   rape_field_size; all cells get the monoculture species (rape), except a flower strip
	   along the northern (top) and western (left) edge of every field. Strip cells are
	   filled in 2 x 2-cell patches, each patch with one random strip species (equal
	   probability), so the strips form a mosaic. After building, the share of strip cells
	   is computed and printed; if it is not within target +/- tolerance, the strip width
	   is changed by 1 cell and the landscape is rebuilt (at most 20 attempts) */
	action create_agricultural_landscape {
		int rape_id <- first(species_type.keys where (species_type[each] = "monoculture"));
		list<int> strip_ids <- species_type.keys where (species_type[each] != "monoculture");
		int cells_per_field <- int(rape_field_size / cell_size);
		int nb_blocks <- (nb_cells + 1) div 2;
		int w <- strip_width_start;
		int attempt <- 0;
		bool accepted <- false;
		loop while: !accepted and attempt < 20 {
			attempt <- attempt + 1;

			/* One random strip species per 2 x 2-cell patch */
			matrix<int> block_species <- matrix_with({nb_blocks, nb_blocks}, 0);
			loop bi from: 0 to: nb_blocks - 1 {
				loop bj from: 0 to: nb_blocks - 1 {
					block_species[bi, bj] <- one_of(strip_ids);
				}
			}

			/* Fill the cells: strip species near the northern / western field edge, rape elsewhere */
			int nb_strip_cells <- 0;
			loop i from: 0 to: nb_cells - 1 {
				loop j from: 0 to: nb_cells - 1 {
					int sp <- rape_id;
					if ((i mod cells_per_field) < w or (j mod cells_per_field) < w) {
						sp <- block_species[i div 2, j div 2];
						nb_strip_cells <- nb_strip_cells + 1;
					}
					plant_species[i, j] <- float(sp);
					max_nectar[i, j] <- species_nectar[sp];
					nectar[i, j] <- species_nectar[sp];
				}
			}

			/* Share check: accept, or adjust the strip width and rebuild */
			strip_share <- nb_strip_cells / (nb_cells * nb_cells);
			write "Attempt " + attempt + ": strip width " + w + " cells (" + (w * cell_size) + " m), strip share "
				+ (round(strip_share * 10000) / 100) + " %";
			if (abs(strip_share - strip_share_target) <= strip_share_tolerance) {
				accepted <- true;
			} else {
				w <- strip_share < strip_share_target ? w + 1 : max(1, w - 1);
			}
		}
		strip_width <- w;
		if (!accepted) {
			write "Strip share not within the accepted range after 20 attempts";
		}
	}

	/* Action prepare_map_legend: stores the lowest and highest species id present in the
	   field, then sets the map colours and legend ids for day 1 */
	action prepare_map_legend {
		map_min_id <- int(min(plant_species));
		map_max_id <- int(max(plant_species));
		do update_map_colors;
	}

	/* Action update_map_colors: builds the map colours for the ids from map_min_id to
	   map_max_id (flower colour if the species flowers today or for 0 = no plant,
	   otherwise not_flowering_color) and the legend ids (0 = no plant only if such cells
	   exist, -1 = not flowering if a species does not flower today, then the species that
	   flower today) */
	action update_map_colors {
		map_colors <- [];
		loop id from: map_min_id to: map_max_id {
			add ((id = 0 or is_flowering(id)) ? species_colors[id] : not_flowering_color) to: map_colors;
		}
		list<int> flowering_ids <- (species_name.keys where is_flowering(each)) sort_by each;
		legend_ids <- (map_min_id = 0 ? [0] : []) + (length(flowering_ids) < length(species_name) ? [-1] : []) + flowering_ids;
	}

	/* Function is_flowering: true if the species flowers on the current simulation day
	   (flowering_start_day <= current_day <= flowering_end_day); false for 0 (no plant) */
	bool is_flowering (int sp) {
		if (sp = 0) { return false; }
		return current_day >= species_start_day[sp] and current_day <= species_end_day[sp];
	}

	/* Reflex skip_night: at night, as soon as every honey bee and wildbee is back home,
	   the step is set to the time left until 06:00, so the rest of the night passes
	   in one single cycle */
	reflex skip_night when: !is_daytime
			and honeybee all_match (each.location = each.home.location)
			and wildbee all_match (each.location = each.home.location) {
		float seconds_of_day <- current_date.hour * 3600.0 + current_date.minute * 60.0 + current_date.second;
		step <- (current_date.hour >= 18 ? 30 #h : 6 #h) - seconds_of_day;
	}

	/* Reflex reset_step: at 06:00, after a skipped night, the step is set back to 1 minute */
	reflex reset_step when: is_daytime and step != 1 #minute {
		step <- 1 #minute;
	}
}

/* Species honeybee_hive: the hive of the honey bee colony, placed in the centre of the landscape */
species honeybee_hive {
	/* Display size of the hive symbol; only for visibility, no effect on the simulation */
	float symbol_size <- 60 #m;

	/* Total nectar delivered to the hive by its honey bees, in µL */
	float stored_nectar <- 0.0;

	/* Dance list: locations (cell centres) of the rich patches that scouts danced for */
	list<point> dance_patches <- [];

	/* Dance list: simulation time (s) until which each dance can be followed,
	   in the same order as dance_patches */
	list<float> dance_end_times <- [];

	/* Reflex remove_old_dances: removes the dances whose time is over; dances are added in
	   time order, so the oldest ones are always at the start of the lists */
	reflex remove_old_dances {
		loop while: !empty(dance_end_times) and first(dance_end_times) <= time {
			remove index: 0 from: dance_end_times;
			remove index: 0 from: dance_patches;
		}
	}

	/* Aspect base: orange-brown square with a black outline */
	aspect base {
		draw square(symbol_size) color: rgb(205, 120, 30) border: #black;
	}
}

/* Species wildbee_nest: the nest of wild bees, placed at a random location in the landscape */
species wildbee_nest {
	/* Display size of the nest symbol; only for visibility, no effect on the simulation */
	float symbol_size <- 40 #m;

	/* Total nectar delivered to this nest by its wildbees, in µL */
	float stored_nectar <- 0.0;

	/* Aspect base: dark brown triangle with a black outline */
	aspect base {
		draw triangle(symbol_size) color: rgb(100, 60, 30) border: #black;
	}
}

/* Species honeybee: a honey bee of the central hive, either a scout or a worker.
   Scouts search for flowering cells (most nectar within their perception radius), collect
   nectar, bring it home and dance for rich patches. Workers wait in the hive for a dance,
   fly to the danced patch, collect nectar there, and return to the same patch as long as
   it is rich */
species honeybee skills: [moving] {
	/* Role of the honey bee: true = scout, false = worker (set at initialisation) */
	bool is_scout <- false;

	/* Hive the honey bee lives in and starts from */
	honeybee_hive home;

	/* Body length of the honey bee (long axis of the ellipse) */
	float body_length <- 15 #mm;

	/* Body width of the honey bee (short axis of the ellipse) */
	float body_width <- 7 #mm;

	/* Movement speed of the honey bee (attribute of the moving skill) */
	float speed <- 4 #m / #s;

	/* Maximum change of heading per step for the random movement, in degrees */
	float turn_amplitude <- 120.0;

	/* Diameter of the display marker; only for visibility at full zoom,
	   it has no effect on the simulation */
	float marker_size <- 20 #m;

	/* Radius within which the honey bee perceives flowering plants: 30 m (6 cells) */
	float perception_radius <- 30 #m;

	/* Maximum distance from the hive in which the honey bee forages (scouts and workers): 2 km */
	float foraging_distance <- 2000 #m;

	/* Maximum amount of nectar the honey bee can carry, in µL */
	float load_capacity <- 40.0;

	/* Amount of nectar collected from one flower, in µL */
	float nectar_per_flower <- 1.0;

	/* Number of flowers the honey bee visits per cycle (1 min) on a flowering cell */
	int flowers_per_cycle <- 10;

	/* Time the honey bee rests in the hive after unloading */
	float rest_duration <- 2 #minute;

	/* Share of the cell's maximum nectar (max_nectar of its species) that must be left
	   for the cell to count as a rich patch: 50 % */
	float rich_share <- 0.5;

	/* Time during which a scout's dance can be followed by workers */
	float dance_duration <- 30 #minute;

	/* Nectar the honey bee currently carries, in µL */
	float load <- 0.0;

	/* Number of cycles the honey bee still rests in the hive */
	int rest_left <- 0;

	/* True while the honey bee flies home (full load, or worker without a patch) */
	bool returning <- false;

	/* Worker: the patch (cell centre) it flies to and collects from; nil = no patch,
	   the worker then waits in the hive for a dance */
	point patch <- nil;

	/* True if the last visited cell still had at least rich_share of its maximum nectar
	   after the visit; used by scouts to decide on a dance and by workers to keep their patch */
	bool last_cell_rich <- false;

	/* Scout: location of the last visited cell, danced for if it was rich */
	point last_cell <- nil;

	/* Plant species whose pollen the honey bee currently carries (several species possible);
	   cleared when it unloads in the hive */
	list<int> pollen <- [];

	/* Reflex daily_activity: during daytime, the honey bee either rests in the hive,
	   flies home, or forages as a scout or as a worker */
	reflex daily_activity when: is_daytime {
		if (rest_left > 0) {
			rest_left <- rest_left - 1;
		} else if (returning or load >= load_capacity) {
			do return_home;
		} else if (is_scout) {
			do scout_forage;
		} else {
			do worker_forage;
		}
	}

	/* Action return_home: flies straight to the hive (at most speed * step = 240 m per step);
	   on arrival, unloads into the hive's stored nectar; a scout dances for its last cell if
	   it was rich (added to the hive's dance list for dance_duration); a worker keeps its
	   patch only if it was still rich; the pollen is deposited (cleared); then the honey bee
	   rests for rest_duration */
	action return_home {
		returning <- true;
		do goto target: home.location speed: speed;
		if (location = home.location) {
			home.stored_nectar <- home.stored_nectar + load;
			load <- 0.0;
			pollen <- [];
			if (is_scout and last_cell != nil and last_cell_rich) {
				home.dance_patches <- home.dance_patches + [last_cell];
				home.dance_end_times <- home.dance_end_times + [time + dance_duration];
			}
			if (!is_scout and !last_cell_rich) {
				patch <- nil;
			}
			last_cell <- nil;
			returning <- false;
			rest_left <- int(rest_duration / step);
		}
	}

	/* Action scout_forage: searches for the cell with the most nectar within the perception
	   radius; if one is found, the scout flies to it and collects nectar in the same cycle;
	   otherwise it wanders randomly (speed * step = 240 m) within its foraging distance.
	   The scout does not remember cells and searches again every cycle */
	action scout_forage {
		point flower <- find_richest_flower(location);
		if (flower != nil) {
			do goto target: flower speed: speed;
			do collect_nectar;
			last_cell <- flower;
		} else {
			do wander amplitude: turn_amplitude speed: speed;
			do stay_in_range;
		}
	}

	/* Action worker_forage: a worker without a patch takes a random danced patch from the
	   hive, or waits in the hive if there is no dance; with a patch it flies there and
	   collects nectar. If the patch cell has less than one flower of nectar, the worker
	   searches within its perception radius for the cell with the most nectar and makes it
	   its new patch; if there is none, it forgets the patch and flies home */
	action worker_forage {
		if (patch = nil and !empty(home.dance_patches)) {
			patch <- one_of(home.dance_patches);
		}
		if (patch != nil) {
			do goto target: patch speed: speed;
			if (location = patch) {
				if (cell_nectar(patch) < nectar_per_flower / 1000.0) {
					point other <- find_richest_flower(patch);
					if (other = nil) {
						patch <- nil;
						last_cell_rich <- false;
						returning <- true;
					} else {
						patch <- other;
						do goto target: patch speed: speed;
						do collect_nectar;
					}
				} else {
					do collect_nectar;
				}
			}
		}
	}

	/* Function cell_nectar: nectar (mL) of the cell that contains the given point */
	float cell_nectar (point p) {
		return nectar[min(nb_cells - 1, int(p.x / cell_size)), min(nb_cells - 1, int(p.y / cell_size))];
	}

	/* Function find_richest_flower: returns the centre of the cell within the perception
	   radius around the given point that lies within the foraging distance of the hive,
	   has a plant that flowers today and holds the most nectar (at least one flower);
	   nil if there is none */
	point find_richest_flower (point centre) {
		int ci <- min(nb_cells - 1, int(centre.x / cell_size));
		int cj <- min(nb_cells - 1, int(centre.y / cell_size));
		int r <- int(perception_radius / cell_size);
		point best <- nil;
		float best_nectar <- nectar_per_flower / 1000.0;
		loop i from: max(0, ci - r) to: min(nb_cells - 1, ci + r) {
			loop j from: max(0, cj - r) to: min(nb_cells - 1, cj + r) {
				point c <- {(i + 0.5) * cell_size, (j + 0.5) * cell_size};
				if (nectar[i, j] >= best_nectar and (centre distance_to c) <= perception_radius
						and (home.location distance_to c) <= foraging_distance) {
					int sp <- int(plant_species[i, j]);
					if (sp > 0 and world.is_flowering(sp)) {
						best <- c;
						best_nectar <- nectar[i, j];
					}
				}
			}
		}
		return best;
	}

	/* Action collect_nectar: visits up to flowers_per_cycle flowers on the current cell,
	   limited by the free load capacity and the nectar in the cell; each flower gives
	   nectar_per_flower µL, which is removed from the nectar field (field unit: mL) and from
	   the running nectar total of the species, and the cell is marked as depleted so it
	   regrows. Every visited flower is pollinated if the honey bee already carries pollen
	   of its species; afterwards the honey bee carries pollen of this species. Finally it
	   notes whether the cell is still a rich patch */
	action collect_nectar {
		int i <- min(nb_cells - 1, int(location.x / cell_size));
		int j <- min(nb_cells - 1, int(location.y / cell_size));
		int sp <- int(plant_species[i, j]);
		int free_flowers <- int(floor((load_capacity - load) / nectar_per_flower + 0.000001));
		int cell_flowers <- int(floor(nectar[i, j] * 1000.0 / nectar_per_flower + 0.000001));
		int nb_flowers <- min([flowers_per_cycle, free_flowers, cell_flowers]);
		float amount <- nb_flowers * nectar_per_flower;
		load <- load + amount;
		float new_nectar <- max(0.0, nectar[i, j] - amount / 1000.0);
		if (sp > 0) {
			species_current_nectar[sp] <- species_current_nectar[sp] - (nectar[i, j] - new_nectar) * 1000.0;
		}
		nectar[i, j] <- new_nectar;
		if (nb_flowers > 0) {
			add true at: i * nb_cells + j to: depleted_cells_of_species[sp];
			int events <- (pollen contains sp) ? nb_flowers : nb_flowers - 1;
			if (events > 0) {
				pollinations[i, j] <- pollinations[i, j] + events;
				pollinations_by_honeybees[sp] <- pollinations_by_honeybees[sp] + events;
			}
			if (!(pollen contains sp)) {
				add sp to: pollen;
			}
		}
		last_cell_rich <- max_nectar[i, j] > 0 and nectar[i, j] >= rich_share * max_nectar[i, j];
	}

	/* Action stay_in_range: if the honey bee is farther than foraging_distance from the hive,
	   it is placed on the foraging circle around the hive and turned towards the hive */
	action stay_in_range {
		float d <- location distance_to home.location;
		if (d > foraging_distance) {
			location <- home.location + (location - home.location) * (foraging_distance / d);
			heading <- location towards home.location;
		}
	}

	/* Reflex go_home: at night the honey bee flies straight back to its hive
	   (at most speed * step = 240 m per step) and rests there until 06:00 */
	reflex go_home when: !is_daytime and location != home.location {
		do goto target: home.location speed: speed;
	}

	/* Function follows_dance: true for a worker whose current patch is still in the hive's
	   dance list (flying out, collecting or flying home); same rule as the monitor
	   "Honey bees following a dance" */
	bool follows_dance {
		return !is_scout and patch != nil and (home.dance_patches contains patch);
	}

	/* Function bee_color: orange for scouts, blue for workers following a dance,
	   yellow for the other workers */
	rgb bee_color {
		return is_scout ? #orange : (follows_dance() ? #blue : #yellow);
	}

	/* Aspect base: ellipse with a black outline, rotated to the heading;
	   orange for scouts, blue for workers following a dance, yellow for other workers */
	aspect base {
		draw ellipse(body_length, body_width) color: bee_color() border: #black rotate: heading;
	}

	/* Aspect marker: circle marker_size wide, so the honey bee stays visible when the whole
	   environment is shown; orange for scouts, blue for workers following a dance, yellow
	   for other workers; the outline is the fill colour mixed half with black (a pure black
	   outline made the small markers look black in the 2D display) */
	aspect marker {
		rgb c <- bee_color();
		draw circle(marker_size / 2) color: c border: blend(c, #black, 0.5);
	}
}

/* Species wildbee: a wild bee that, during daytime, searches for flowering plants within its
   perception radius (also plants without nectar, for pollen), collects nectar and pollen and
   pollinates flowers, brings a full load to its nest and rests there for a short time;
   it does not remember flowers and searches again every cycle */
species wildbee skills: [moving] {
	/* Nest the wildbee lives in and starts from */
	wildbee_nest home;

	/* Body length of the wildbee (long axis of the ellipse) */
	float body_length <- 15 #mm;

	/* Body width of the wildbee (short axis of the ellipse) */
	float body_width <- 7 #mm;

	/* Movement speed of the wildbee (attribute of the moving skill) */
	float speed <- 6 #m / #s;

	/* Maximum change of heading per step for the random movement, in degrees */
	float turn_amplitude <- 120.0;

	/* Diameter of the display marker; only for visibility at full zoom,
	   it has no effect on the simulation */
	float marker_size <- 20 #m;

	/* Radius within which the wildbee perceives flowering plants: 20 m (4 cells) */
	float perception_radius <- 20 #m;

	/* Maximum distance from its nest in which the wildbee forages */
	float foraging_distance <- 300 #m;

	/* Maximum amount of nectar the wildbee can carry, in µL */
	float load_capacity <- 20.0;

	/* Amount of nectar collected from one flower, in µL */
	float nectar_per_flower <- 1.0;

	/* Number of flowers the wildbee visits per cycle (1 min) on a flowering cell */
	int flowers_per_cycle <- 10;

	/* Time the wildbee rests in its nest after unloading */
	float rest_duration <- 2 #minute;

	/* Nectar the wildbee currently carries, in µL */
	float load <- 0.0;

	/* Number of cycles the wildbee still rests in its nest */
	int rest_left <- 0;

	/* Plant species whose pollen the wildbee currently carries (several species possible);
	   cleared when it unloads in its nest */
	list<int> pollen <- [];

	/* Reflex daily_activity: during daytime, the wildbee either rests in its nest,
	   flies home with a full load, or forages (searches, flies to a flower, collects) */
	reflex daily_activity when: is_daytime {
		if (rest_left > 0) {
			rest_left <- rest_left - 1;
		} else if (load >= load_capacity) {
			do return_home;
		} else {
			do forage;
		}
	}

	/* Action return_home: flies straight to the nest (at most speed * step = 360 m per step);
	   on arrival, adds the load to the nest's stored nectar, empties the load, deposits
	   (clears) its pollen and starts resting for rest_duration */
	action return_home {
		do goto target: home.location speed: speed;
		if (location = home.location) {
			home.stored_nectar <- home.stored_nectar + load;
			load <- 0.0;
			pollen <- [];
			rest_left <- int(rest_duration / step);
		}
	}

	/* Action forage: searches for a random suitable flower cell; if one is found, the
	   wildbee flies to it and visits its flowers in the same cycle; otherwise it wanders
	   randomly (speed * step = 360 m) and is kept within its foraging distance */
	action forage {
		point flower <- find_flower();
		if (flower != nil) {
			do goto target: flower speed: speed;
			do collect_nectar;
		} else {
			do wander amplitude: turn_amplitude speed: speed;
			do stay_in_range;
		}
	}

	/* Function find_flower: returns the centre of a random cell within the perception
	   radius that lies within the foraging distance of the nest and has a plant that
	   flowers today; nectar plants need at least the nectar of one flower, plants without
	   nectar (pollen only, e.g. poppy) are always suitable; nil if there is none */
	point find_flower {
		int ci <- min(nb_cells - 1, int(location.x / cell_size));
		int cj <- min(nb_cells - 1, int(location.y / cell_size));
		int r <- int(perception_radius / cell_size);
		list<point> candidates <- [];
		loop i from: max(0, ci - r) to: min(nb_cells - 1, ci + r) {
			loop j from: max(0, cj - r) to: min(nb_cells - 1, cj + r) {
				point c <- {(i + 0.5) * cell_size, (j + 0.5) * cell_size};
				if ((location distance_to c) <= perception_radius and (home.location distance_to c) <= foraging_distance) {
					int sp <- int(plant_species[i, j]);
					if (sp > 0 and world.is_flowering(sp)
							and (max_nectar[i, j] = 0.0 or nectar[i, j] >= nectar_per_flower / 1000.0)) {
						add c to: candidates;
					}
				}
			}
		}
		return empty(candidates) ? nil : one_of(candidates);
	}

	/* Action collect_nectar: visits flowers on the current cell. On a nectar plant, up to
	   flowers_per_cycle flowers, limited by the free load capacity and the nectar in the
	   cell; each flower gives nectar_per_flower µL, removed from the nectar field (mL) and
	   from the running nectar total of the species, and the cell is marked as depleted so
	   it regrows. On a plant without nectar, flowers_per_cycle flowers are visited for
	   pollen only. Every visited flower is pollinated if the wildbee already carries pollen
	   of its species; afterwards the wildbee carries pollen of this species */
	action collect_nectar {
		int i <- min(nb_cells - 1, int(location.x / cell_size));
		int j <- min(nb_cells - 1, int(location.y / cell_size));
		int sp <- int(plant_species[i, j]);
		int nb_flowers <- flowers_per_cycle;
		if (max_nectar[i, j] > 0) {
			int free_flowers <- int(floor((load_capacity - load) / nectar_per_flower + 0.000001));
			int cell_flowers <- int(floor(nectar[i, j] * 1000.0 / nectar_per_flower + 0.000001));
			nb_flowers <- min([flowers_per_cycle, free_flowers, cell_flowers]);
			float amount <- nb_flowers * nectar_per_flower;
			load <- load + amount;
			float new_nectar <- max(0.0, nectar[i, j] - amount / 1000.0);
			species_current_nectar[sp] <- species_current_nectar[sp] - (nectar[i, j] - new_nectar) * 1000.0;
			nectar[i, j] <- new_nectar;
			if (amount > 0) {
				add true at: i * nb_cells + j to: depleted_cells_of_species[sp];
			}
		}
		if (nb_flowers > 0) {
			int events <- (pollen contains sp) ? nb_flowers : nb_flowers - 1;
			if (events > 0) {
				pollinations[i, j] <- pollinations[i, j] + events;
				pollinations_by_wildbees[sp] <- pollinations_by_wildbees[sp] + events;
			}
			if (!(pollen contains sp)) {
				add sp to: pollen;
			}
		}
	}

	/* Action stay_in_range: if the wildbee is farther than foraging_distance from its nest,
	   it is placed on the foraging circle around the nest and turned towards the nest */
	action stay_in_range {
		float d <- location distance_to home.location;
		if (d > foraging_distance) {
			location <- home.location + (location - home.location) * (foraging_distance / d);
			heading <- location towards home.location;
		}
	}

	/* Reflex go_home: at night the wildbee flies straight back to its nest
	   (at most speed * step = 360 m per step) and rests there until 06:00 */
	reflex go_home when: !is_daytime and location != home.location {
		do goto target: home.location speed: speed;
	}

	/* Aspect base: black ellipse with a yellow outline, rotated to the heading */
	aspect base {
		draw ellipse(body_length, body_width) color: #black border: #yellow rotate: heading;
	}

	/* Aspect marker: black circle with a thin yellow outline (0.5 screen pixels), marker_size
	   wide, so the wildbee stays visible when the whole environment is shown */
	aspect marker {
		draw circle(marker_size / 2) color: #black border: #yellow width: 0.5;
	}
}

/* Experiment bee_environment: runs the simulation with a graphical display */
experiment bee_environment type: gui {
	/* Parameter scenario: chooses the landscape (biodiversity or agriculture) */
	parameter "Scenario" var: scenario;

	/* Output: the displays shown during the simulation */
	output {
		/* Display bee_display: shows the plant species, the hives and nests, and the bees;
		   the plant mesh is drawn first, then hive and nests, then the bee markers,
		   then the true-size bees, and the legend on top. The nectar field is not shown.
		   2D (Java2D) display instead of 3D, as a test whether it runs faster */
		display bee_display type: 2d {
			/* Plant species field as a flat map: each species id gets its colour from
			   map_colors (flower colour while flowering, not_flowering_color otherwise, 0 = no plant);
			   the colours change once a day, so the map is redrawn every cycle */
			mesh plant_species color: palette(map_colors) scale: 0.0 refresh: true;
			species honeybee_hive aspect: base;
			species wildbee_nest aspect: base;
			species honeybee aspect: marker;
			species wildbee aspect: marker;
			species honeybee aspect: base;
			species wildbee aspect: base;

			/* Legend: current day, date, clock time and day phase, the hive, nest and bee
			   symbols (including the blue workers following a dance), then one colour square
			   and name for no plant, not flowering and each species that flowers today;
			   the height adapts to the number of legend entries */
			overlay position: {10 #px, 10 #px} size: {230 #px, (185 + length(legend_ids) * 20) #px} background: #white transparency: 0.2 border: #black rounded: true {
				draw "Day " + current_day + " (" + current_date.day + "." + current_date.month + ".) "
					+ string(current_date, "HH:mm") + " - " + (is_daytime ? "day" : "night")
					at: {10 #px, 20 #px} color: #black font: font("Helvetica", 12, #bold);

				/* Hive, nest and bee symbols */
				draw square(12 #px) at: {18 #px, 45 #px} color: rgb(205, 120, 30) border: #black;
				draw "honey bee hive" at: {32 #px, 50 #px} color: #black font: font("Helvetica", 11, #plain);
				draw triangle(12 #px) at: {18 #px, 65 #px} color: rgb(100, 60, 30) border: #black;
				draw "wild bee nest" at: {32 #px, 70 #px} color: #black font: font("Helvetica", 11, #plain);
				draw circle(6 #px) at: {18 #px, 85 #px} color: #orange border: #black;
				draw "honey bee scout" at: {32 #px, 90 #px} color: #black font: font("Helvetica", 11, #plain);
				draw circle(6 #px) at: {18 #px, 105 #px} color: #yellow border: #black;
				draw "honey bee worker" at: {32 #px, 110 #px} color: #black font: font("Helvetica", 11, #plain);
				draw circle(6 #px) at: {18 #px, 125 #px} color: #blue border: #black;
				draw "honey bee following a dance" at: {32 #px, 130 #px} color: #black font: font("Helvetica", 11, #plain);
				draw circle(6 #px) at: {18 #px, 145 #px} color: #black border: #yellow;
				draw "wild bee" at: {32 #px, 150 #px} color: #black font: font("Helvetica", 11, #plain);

				/* Plant colours of the active scenario: no plant, not flowering, and the
				   species that flower today */
				loop k from: 0 to: length(legend_ids) - 1 {
					int id <- legend_ids[k];
					float y <- 175 #px + k * 20 #px;
					draw square(12 #px) at: {18 #px, y} color: (id = -1 ? not_flowering_color : species_colors[id]) border: #black;
					draw (id = -1 ? "not flowering" : (id = 0 ? "no plant" : species_name[id])) at: {32 #px, y + 5 #px}
						color: #black font: font("Helvetica", 11, #plain);
				}
			}
		}

		/* Display nectar_chart: bar chart of the current mean nectar per flower of each plant
		   species (µL), one bar per species name of the scenario's plant table, in id order:
		   running total in species_current_nectar / (number of cells of the species *
		   flowers per cell); 0 for a species without cells or flowers; each bar has the
		   flower colour of its species from species_colors (as in the legend); linear y-axis */
		display nectar_chart type: 2d {
			chart "Current mean nectar per flower of each plant species" type: histogram
					x_label: "plant species" y_label: "mean nectar per flower (µL)" series_label_position: xaxis {
				datalist (species_name.keys sort_by each) collect species_name[each]
					value: (species_name.keys sort_by each) collect
						((length(cells_of_species[each]) * species_flowers[each]) = 0 ? 0.0
							: species_current_nectar[each] / (length(cells_of_species[each]) * species_flowers[each]))
					color: (species_name.keys sort_by each) collect species_colors[each];
			}
		}

		/* Display pollination_charts: two time series side by side, cumulative pollinations
		   per plant species since the start, left by honey bees (pollinations_by_honeybees),
		   right by wild bees (pollinations_by_wildbees); one line per species of the plant
		   table, in its species colour. The display is updated only at each full hour
		   (current_date.minute = 0, also at 06:00 after a skipped night), so one point per
		   hour is added; the x-axis is the time step (cycle), the y-axis the pollinations */
		display pollination_charts type: 2d refresh: current_date.minute = 0 {
			/* Chart: cumulative pollinations per species by honey bees */
			chart "Pollinations by honey bees (cumulative)" type: series
					size: {0.5, 1.0} position: {0.0, 0.0}
					x_label: "time step (cycle)" y_label: "pollinations" {
				datalist legend: (species_name.keys sort_by each) collect species_name[each]
					value: (species_name.keys sort_by each) collect pollinations_by_honeybees[each]
					color: (species_name.keys sort_by each) collect species_colors[each];
			}
			/* Chart: cumulative pollinations per species by wild bees */
			chart "Pollinations by wild bees (cumulative)" type: series
					size: {0.5, 1.0} position: {0.5, 0.0}
					x_label: "time step (cycle)" y_label: "pollinations" {
				datalist legend: (species_name.keys sort_by each) collect species_name[each]
					value: (species_name.keys sort_by each) collect pollinations_by_wildbees[each]
					color: (species_name.keys sort_by each) collect species_colors[each];
			}
		}

		/* Monitor: workers that are in the hive and have no patch, i.e. wait for a dance
		   (resting workers included; at night all workers without a patch) */
		monitor "Honey bees in hive waiting for a dance" value: honeybee count (!each.is_scout
			and each.patch = nil and each.location = each.home.location);

		/* Monitor: workers whose current patch is still in the hive's dance list (flying out,
		   collecting or flying home); workers that switched to a nearby cell, or whose dance
		   has expired, are not counted */
		monitor "Honey bees following a dance" value: honeybee count (!each.is_scout
			and each.patch != nil and (each.home.dance_patches contains each.patch));

		/* Monitor: number of active dances in the hive's dance list (each lasts dance_duration);
		   one scout can have several active dances */
		monitor "Scouts performing a dance" value: sum(honeybee_hive collect length(each.dance_patches));
	}
}
