package swd_engine

import "core:math"
import "core:math/rand"
import "core:time"

Agent :: struct {
	name:          string,
	move_selector: proc(_: ^Game, _: int) -> Move,
	think_time_ms: int,
}

get_agent_move :: proc(game: ^Game, agent: Agent) -> Move {
	return agent.move_selector(game, agent.think_time_ms)
}

// agents
clair_voyant_3s: Agent = {"Clair Voyant (3s)", get_move_cheating_mcts_uct, 3000}
clair_voyant_1s: Agent = {"Clair Voyant (3s)", get_move_cheating_mcts_uct, 1000}
clair_voyant_3ms: Agent = {"Clair Voyant (3ms)", get_move_cheating_mcts_uct, 3}
clair_voyant_2ms: Agent = {"Clair Voyant (2ms)", get_move_cheating_mcts_uct, 2}

get_move_random :: proc(game: ^Game, think_time_ms: int = 0) -> (selected_move: Move) {
	if think_time_ms > 0 {
		time.sleep(time.Millisecond * time.Duration(think_time_ms))
	}
	set_valid_moves(game)
	selected_move = rand.choice(game.valid_moves_buf^[:])
	return
}

get_move_cheating_mcts_uct :: proc(
	game: ^Game,
	think_time_ms: int = 3000,
) -> (
	selected_move: Move,
) {
	if game.completed {return}
	agent_player := int(game.turn_player)
	Node :: struct {
		parent:           int,
		first_child:      int,
		//MCTS stuff
		visits:           f32,
		win_count:        f32,
		valid_move_count: int,
		expansion_count:  int,
		//game stuff
		decision_maker:   int,
	}
	tree := make([dynamic]Node, 0, 100_000)
	defer delete(tree)

	parent_moves := make([dynamic]Move, 0, 100_000)
	defer delete(parent_moves)

	root_node := Node {
		parent         = -1,
		first_child    = -1,
		decision_maker = agent_player,
	}

	valid_move_buf: Valid_Moves_Buffer
	mcts_game: Game = game^
	mcts_game.valid_moves_buf = &valid_move_buf
	set_valid_moves(&mcts_game)
	mcts_game.move_res_log_buf = nil

	root_node.valid_move_count = len(mcts_game.valid_moves_buf)
	append(&tree, root_node)
	append(&parent_moves, {})


	uct :: proc(q, ns, nsa: f32, c: f32 = math.SQRT_TWO) -> f32 {
		return q + c * math.sqrt(math.ln(ns) / nsa)
	}

	start_time := time.now()
	think_time := time.Duration(think_time_ms) * time.Millisecond
	curr_node_idx: int
	curr_node: Node
	sim_move: Move
	roll_out_count: int
	for {
		// 1. selection
		curr_node_idx = 0
		curr_node = tree[curr_node_idx]
		// while parent is fully expanded, we are selecting nodes based on max uct of children
		for !mcts_game.completed && curr_node.valid_move_count == curr_node.expansion_count {
			first_child_idx := curr_node.first_child
			last_child_idx := curr_node.first_child + curr_node.valid_move_count - 1
			curr_child_uct: f32
			max_uct: f32 = math.NEG_INF_F32
			best_child_idx: int
			for child_idx in first_child_idx ..= last_child_idx {
				curr_child := tree[child_idx]
				curr_child_uct = uct(
					curr_child.win_count / curr_child.visits,
					curr_node.visits,
					curr_child.visits,
				)
				if curr_child_uct > max_uct {
					max_uct = curr_child_uct
					best_child_idx = child_idx
				}
			}
			execute_move_unsafe(parent_moves[best_child_idx], &mcts_game)
			curr_node_idx = best_child_idx
			curr_node = tree[curr_node_idx]
		}

		// 2. expansion
		if !mcts_game.completed {
			// check if 1st expansion.
			// shuffling the moves upfront saves generating moves and choosing random during expansion
			if curr_node.expansion_count == 0 {
				set_valid_moves(&mcts_game)
				valid_count := len(valid_move_buf)
				tree[curr_node_idx].valid_move_count = valid_count
				if len(valid_move_buf) != 0 {
					rand.shuffle(valid_move_buf[:])
					append(&parent_moves, ..valid_move_buf[:])
					curr_child_idx := len(tree)
					tree[curr_node_idx].first_child = curr_child_idx
					for i in 0 ..< valid_count {
						append(
							&tree,
							{
								parent = curr_node_idx,
								first_child = -1,
								valid_move_count = -1,
								decision_maker = int(mcts_game.turn_player),
							},
						)
					}
				}
			}

			// expand proper by selecting the next one along
			next_node_idx := tree[curr_node_idx].first_child + tree[curr_node_idx].expansion_count
			tree[curr_node_idx].expansion_count += 1
			execute_move_unsafe(parent_moves[next_node_idx], &mcts_game)
			curr_node_idx = next_node_idx
		}
		// simulate
		for !mcts_game.completed {
			sim_move = get_move_random(&mcts_game)
			execute_move_unsafe(sim_move, &mcts_game)
		}
		roll_out_count += 1

		// backpropagate
		for {
			if mcts_game.winner == tree[curr_node_idx].decision_maker {
				tree[curr_node_idx].win_count += 1
			} else {
				tree[curr_node_idx].win_count += 0.5
			}
			tree[curr_node_idx].visits += 1
			curr_node_idx = tree[curr_node_idx].parent
			if curr_node_idx == -1 {break}
		}

		if time.diff(start_time, time.now()) > think_time {break}

		// reset the game
		mcts_game = game^
		mcts_game.valid_moves_buf = &valid_move_buf
		mcts_game.move_res_log_buf = nil
	}

	// choose move with most visits
	max_visits: f32 = math.NEG_INF_F32
	for i in 1 ..= tree[0].valid_move_count {
		if tree[i].visits > max_visits {
			max_visits = tree[i].visits
			selected_move = parent_moves[i]
		}
	}

	return
}

