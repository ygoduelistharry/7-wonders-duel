package swd_sim

import swd "../swd_engine"
import "base:runtime"
import "core:fmt"
import "core:prof/spall"
import "core:sync"
import "core:time"


ENABLE_SPALL :: #config(ENABLE_SPALL, false)
when ENABLE_SPALL {
	spall_ctx: spall.Context
	@(thread_local)
	spall_buffer: spall.Buffer

	@(instrumentation_enter)
	spall_enter :: proc "contextless" (
		proc_address, call_site_return_address: rawptr,
		loc: runtime.Source_Code_Location,
	) {
		spall._buffer_begin(&spall_ctx, &spall_buffer, "", "", loc)
	}

	@(instrumentation_exit)
	spall_exit :: proc "contextless" (
		proc_address, call_site_return_address: rawptr,
		loc: runtime.Source_Code_Location,
	) {
		spall._buffer_end(&spall_ctx, &spall_buffer)
	}
}

main :: proc() {
	fmt.printfln("Running random simulations!")
	run_count := 10
	game: swd.Game
	selected_move: swd.Move
	start_tick := time.tick_now()

	when ENABLE_SPALL {
		spall_ctx = spall.context_create("trace_test.spall")
		defer spall.context_destroy(&spall_ctx)

		buffer_backing := make([]u8, spall.BUFFER_DEFAULT_SIZE)
		defer delete(buffer_backing)

		spall_buffer = spall.buffer_create(buffer_backing, u32(sync.current_thread_id()))
		defer spall.buffer_destroy(&spall_ctx, &spall_buffer)
	}

	valid_move_buffer: swd.Valid_Moves_Buffer

	wins: [3]int
	agents: #sparse[swd.Player_ID]swd.Agent = {
		.P1 = swd.clair_voyant_3s,
		.P2 = swd.clair_voyant_3ms,
	}

	for run in 0 ..< run_count {
		game = swd.create_new_game(&valid_move_buffer, nil)
		for game.completed == false {
			agent := agents[game.turn_player]
			selected_move = agent.move_selector(&game, agent.think_time_ms)
			swd.execute_move_unsafe(selected_move, &game)
		}
		winner_name: string
		wins[game.winner + 1] += 1
		if game.winner == 0 {
			winner_name = "Draw"
		} else {
			winner_name = agents[swd.Player_ID(game.winner)].name
		}
		fmt.printfln("Game %v winner: %v!", run + 1, winner_name)
	}
	fmt.printfln("Score: %v", wins)
	fmt.printfln("%v wins: %v", agents[.P1].name, wins[0])
	fmt.printfln("%v wins: %v", agents[.P2].name, wins[2])
}

