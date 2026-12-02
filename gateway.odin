package fluxer

import "base:runtime"
import "core:c"
import "core:encoding/json"
import "core:fmt"
import "core:mem"
import "core:strings"
import "core:thread"
import "core:time"
import "vendor:curl"

Gateway_Opcode :: enum u8 {
	Dispatch           = 0, // Server to client. An event with its name in t and a sequence in s
	Heartbeat          = 1, // Both ways. The client sends its last sequence or null in d. Respond to a server heartbeat at once
	Identify           = 2, // Client to server. Starts a session with an Identify object
	Presence_Update    = 3, // 	Client to server. A Presence Update object
	Voice_State_Update = 4, // Voice State Update and Voice Server Update
	Resume             = 6, // Replayed Dispatches and Resumed, Invalid Session, a close frame, or no response while rate limited
	Hello              = 10, // Server to client, with heartbeat_interval, as soon as the WebSocket opens
	Heartbeat_ACK      = 11, // Server to client, with no d, for each accepted heartbeat
}

Close_Code :: enum u16 {
	Unknown               = 4000,
	Unknown_Opcode        = 4001,
	Decode_Error          = 4002,
	Not_Authenticated     = 4003,
	Authentication_Failed = 4004,
	Already_Authenticated = 4005,
	Invalid_Sequence      = 4007,
	Rate_Limited          = 4008,
	Session_Timeout       = 4009,
	Invalid_Shard         = 4010,
	Sharding_Required     = 4011,
	Invalid_API_Version   = 4012,
}

Gateway_Message :: struct {
	op: Gateway_Opcode,
	t:  string, // Uppercase event name (Dispatch only)
	s:  int, // Non-negative session sequence (Dispatch only)
	d:  Gateway_Data, // The opcode data, which Heartbeat ACK and Reconnect leave out
}

Gateway_Data :: union {
	Gateway_Hello,
	Gateway_Identify,
	Dispatch_Ready,
	Dispatch_Message,
}

Gateway_Hello :: struct {
	heartbeat_interval: int,
}

Gateway_Identify :: struct {
	token:      string,
	properties: struct {
		os:      string,
		browser: string,
		device:  string,
	},
}

Dispatch_Ready :: struct {
	session_id:           string,
	version:              int,
	user:                 User,
	guilds:               [dynamic]Guild_Ready,
	private_channels:     [dynamic]Channel,
	relationships:        [dynamic]Relationship,
	presences:            [dynamic]Presence, // Always empty for a bot session.
	users:                [dynamic]Partial_User,
	sessions:             [dynamic]Session_Presence,
	read_states:          [dynamic]Read_State,
	user_settings:        User_Settings,
	user_guild_settings:  [dynamic]User_Guild_Settings,
	notes:                map[Snowflake]string,
	pinned_dms:           [dynamic]Snowflake,
	favorite_memes:       [dynamic]Meme,
	webauthn_credentials: [dynamic]Web_Authn,
	rtc_regions:          [dynamic]Rtc_Region,
	country_code:         string,
	latitude:             string,
	longitude:            string,
	auth_session_id_hash: string,
	shard:                [dynamic]int,
	// _timings:             any,
	// _timings_gw:          any,
}

// A message was created. The payload is the message object with these fields added.
Dispatch_Message :: struct {
	channel_type: Channel_Type,
	nicks:        map[Snowflake]string, // 	Group direct message nicknames, when the group has any
	mention_here: bool,
	guild_id:     Snowflake,
	member:       Guild_Member,
	using _:      Message,
}

connect_to_gateway :: proc(bot: ^Client) -> (ok: bool) {
	gateway_thread := thread.create(_gateway_thread_loop)
	gateway_thread.data = bot
	bot.gateway_data.gateway_thread = gateway_thread
	thread.start(gateway_thread)

	return true
}

disconnect_from_gateway :: proc(bot: ^Client) -> (ok: bool) {
	ok = false
	if bot.gateway_data.curl_handle == nil || bot.gateway_data.gateway_thread == nil {
		fmt.println(
			"[WARNING]: Tried to disconnect from the gateway without connecting first.\nDoing nothing.",
		)
		return false
	}

	bot.gateway_data.wants_to_disconnect = true
	thread.join(bot.gateway_data.gateway_thread)
	return true
}

@(private = "file")
_gateway_thread_loop :: proc(t: ^thread.Thread) {
	GATEWAY_THREAD_SLEEP_TIME_MS :: 100
	bot := cast(^Client)t.data

	assert(len(bot.gateway_url) > 0)

	gateway_url_with_params := fmt.aprintf("{}?v={}", bot.gateway_url, 1)

	h := curl.easy_init()
	curl.easy_setopt(h, .URL, gateway_url_with_params)
	curl.easy_setopt(h, .CONNECT_ONLY, 2)

	res_code := curl.easy_perform(h)
	if res_code != .E_OK {
		fmt.printfln("Websocket error from curl: {}", curl.easy_strerror(res_code))
		return
	}

	bot.gateway_data.curl_handle = h
	for {
		if bot == nil {
			return
		}

		if bot.gateway_data.curl_handle == nil {
			continue
		}

		if bot.gateway_data.wants_to_disconnect {
			return
		}

		if bot.gateway_data.heartbeat_interval_ms != 0 {
			if bot.gateway_data.since_last_heartbeat >= bot.gateway_data.heartbeat_interval_ms {
				_send_heartbeat(bot)
			}
		}

		// From Fluxer docs: -
		// A client message can be at most 16,384 bytes on the wire and 16,384 bytes after decompression.
		// A larger one closes with 4002.
		// - So we'll just assume that works here.
		BUFFER_SIZE :: mem.Byte * 16_384
		h := bot.gateway_data.curl_handle.(^curl.CURL)
		rec_buffer: [BUFFER_SIZE]byte
		recv_siz: c.size_t
		meta: ^curl.ws_frame

		curl.ws_recv(h, raw_data(rec_buffer[:]), BUFFER_SIZE, &recv_siz, &meta)

		if recv_siz > 0 {
			if .Debug in debug_level {
				fmt.printfln(
					"Received: {} bytes\nBuffer contents: {}",
					recv_siz,
					transmute(string)rec_buffer[:auto_cast recv_siz],
				)
			}

			msg_data := rec_buffer[:auto_cast recv_siz]

			// This is very messy compared to unmarshal.
			// Unmarshal isn't working though!
			// It unmarshals everything except the "d" in the payload
			// which we describe as a Gateway_Data union.
			// I'm assuming it's a union issue with unmarshal.
			json_data, json_err := json.parse(msg_data)
			defer json.destroy_value(json_data)

			root := json_data.(json.Object)
			assert(root != nil)

			op_code := cast(Gateway_Opcode)root["op"].(json.Float)
			if op_code == .Heartbeat {
				_send_heartbeat(bot)
			}

			unmarshal_object :: proc(json_object: json.Object, ptr: ^$T) {
				json_as_string, json_as_string_err := json.unparse(json_object)
				if json_as_string_err != nil {
					fmt.printfln("[ERROR]: {}", json_as_string_err)
					if Debug_Level.Verbose in debug_level {
						fmt.printfln("[ERROR]: {}", json_as_string)
					}
				}

				unmarshal_err := json.unmarshal(transmute([]byte)json_as_string, ptr)
				if unmarshal_err != nil {
					fmt.printfln("[ERROR]: {}", unmarshal_err)
				}
			}

			switch op_code {
			case .Dispatch:
				data_struct: json.Object

				event_name, event_name_ok := root["t"].(json.String)
				assert(event_name_ok)

				// TODO: Resume replace session.
				if event_name != "SESSIONS_REPLACE" {
					data_struct = root["d"].(json.Object)
				}

				sequence, sequence_ok := root["s"].(json.Float)
				assert(sequence_ok)

				bot.gateway_data.last_dispatch_sequence = cast(int)sequence
				switch event_name {
				case "READY":
					ready_msg: Dispatch_Ready
					unmarshal_object(data_struct, &ready_msg)

					bot.gateway_data.is_now_ready = true
					bot.events.ready(bot, ready_msg)
				case "MESSAGE_CREATE":
					msg: Dispatch_Message
					unmarshal_object(data_struct, &msg)

					bot.events.message_create(bot, msg)
				case "SESSIONS_REPLACE":

				}

			case .Heartbeat:
			case .Identify:
			case .Presence_Update:
			case .Voice_State_Update:
			case .Resume:
			case .Hello:
				data_struct := root["d"].(json.Object)
				hello: Gateway_Hello
				unmarshal_object(data_struct, &hello)

				bot.gateway_data.heartbeat_interval_ms = hello.heartbeat_interval
				_send_heartbeat(bot)
				{
					// Not really important but we can do it so whatever...
					os_str := fmt.tprintf("{}", ODIN_OS)
					os_str, _ = strings.to_lower(os_str, context.temp_allocator)

					cmd := Gateway_Message {
						op = .Identify,
						d = Gateway_Identify{token = bot.token, properties = {os = os_str}},
					}

					cmd_as_json, cmd_err := json.marshal(cmd)

					sent: c.size_t = len(cmd_as_json)
					identify_result_code := curl.ws_send(
						h,
						raw_data(cmd_as_json),
						auto_cast len(cmd_as_json),
						auto_cast &sent,
						0,
						curl.WS_BINARY,
					)
				}
			case .Heartbeat_ACK:
				if .Verbose in debug_level {
					fmt.println("Fluxer just ACK'd our heartbeat.")
				}
			}
		}

		bot.gateway_data.since_last_heartbeat += GATEWAY_THREAD_SLEEP_TIME_MS
		time.sleep(time.Millisecond * GATEWAY_THREAD_SLEEP_TIME_MS)
	}
}

@(private = "file")
_send_heartbeat :: proc(bot: ^Client, num_retries: int = 3) {
	assert(bot.gateway_data.curl_handle != nil)
	h := bot.gateway_data.curl_handle.(^curl.CURL)

	hb_json_str := fmt.tprintf("{{\"op\":1,\"d\":{}}}", bot.gateway_data.last_dispatch_sequence)
	if bot.gateway_data.last_dispatch_sequence == 0 {
		hb_json_str = "{\"op\":1,\"d\":null}"
	}

	if .Verbose in debug_level {
		fmt.printfln("Sending heartbeat: {}", hb_json_str)
	}

	as_bytes := str_to_bytes(hb_json_str)
	sent: c.size_t
	heartbeat_response_code := curl.ws_send(
		h,
		raw_data(as_bytes),
		auto_cast len(as_bytes),
		auto_cast &sent,
		0,
		curl.WS_BINARY,
	)

	if heartbeat_response_code != .E_OK {
		attempts := 0
		for attempts < num_retries && heartbeat_response_code != .E_OK {
			heartbeat_response_code = curl.ws_send(
				h,
				raw_data(as_bytes),
				auto_cast len(as_bytes),
				auto_cast &sent,
				0,
				curl.WS_BINARY,
			)
		}
	}

	bot.gateway_data.since_last_heartbeat = 0
}
