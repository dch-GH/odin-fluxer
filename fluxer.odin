package fluxer

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:strings"
import "core:thread"
import "core:time"
import http "odin-http"
import client "odin-http/client"
import "vendor:curl"

FLUXER_SITE_URL :: "https://fluxer.com"

// Epoch offset for Fluxer (identical to Discord).
// This is = 2015-01-01T00:00:00.000Z
EPOCH: i64 : 1420070400000

Debug_Level :: enum u8 {
	Info,
	Debug,
	Verbose,
}

debug_level: bit_set[Debug_Level]

// We use language like "bot" in this file because of the http "client" name collision.
// In reality, things like Discord or Fluxer libraries are really meant to be generic "clients" or
// "applications", not specifically limited to just "bots".
Client :: struct {
	token:          string,
	public_api_url: string,
	gateway_url:    string,
	gateway_data:   struct {
		gateway_thread:         ^thread.Thread,
		curl_handle:            Maybe(^curl.CURL),
		session_id:             string,
		wants_to_disconnect:    bool,
		heartbeat_interval_ms:  int,
		since_last_heartbeat:   int,
		last_dispatch_sequence: int,
		// An Identify can stay pending with no reply while the Gateway is busy.
		// Keep heartbeating until Ready arrives.
		// An Identify or Resume over the per-IP budget is dropped without a reply, and you need to send it again later.
		// Any command other than Heartbeat, Identify or Resume before Ready closes with 4003, and an Identify or Resume on a socket that already has a session closes with 4005.
		is_now_ready:           bool,
	},
	events:         struct {
		ready:          proc(bot: ^Client, event: Dispatch_Ready),
		message_create: proc(bot: ^Client, event: Dispatch_Message),
	},
}

login :: proc(token: string, allocator := context.allocator) -> (bot: Client, ok: bool) {
	context.allocator = allocator

	bot = Client {
		token = token,
	}
	ok = false

	// Get the Instance discovery object
	well_known_url: string = strings.concatenate({FLUXER_SITE_URL, "/.well-known/fluxer"})

	res, res_error := client.get(well_known_url, context.temp_allocator)
	assert(res_error == nil, fmt.tprintf("Got response error: {}", res_error))

	if res_error == nil {
		body, body_allocation, _ := client.response_body(&res)
		defer client.body_destroy(body, body_allocation)

		switch b in body {
		case client.Body_Plain:
			instance: Instance_Discovery
			json_err := json.unmarshal(
				transmute([]byte)b,
				&instance,
				allocator = context.temp_allocator,
				flags = {.Skip_Validation},
			)
			fmt.assertf(json_err == nil, "{}", json_err)
			bot.public_api_url = strings.concatenate({instance.endpoints.api_public, "/v1"})
			bot.gateway_url = instance.endpoints.gateway
			auth_url := strings.concatenate({bot.public_api_url, "/auth"})

			req: client.Request
			client.request_init(&req, .Get)
			http.headers_set_content_type(&req.headers, .Json)
			http.headers_set(&req.headers, "Authorization", strings.concatenate({"Bot ", token}))
			defer client.request_destroy(&req)

			auth_res, err := client.request(&req, auth_url)
			if err != nil {
				fmt.printf("Request failed: %s", err)
				return
			}
			defer client.response_destroy(&auth_res)

			auth_body, auth_allocation, berr := client.response_body(&auth_res)
			if berr != nil {
				fmt.printf("Error retrieving response body: %s", berr)
				return
			}
			defer client.body_destroy(auth_body, auth_allocation)
			ok = true
		case client.Body_Url_Encoded:
		case client.Body_Error:
		}
	}

	// client.request_destroy(&req)
	return
}

route :: proc(
	bot: Client,
	route: string,
	allocator := context.allocator,
) -> (
	json_body: string,
	ok: bool,
) {
	context.allocator = allocator
	json_body = ""
	ok = false

	url := strings.concatenate({bot.public_api_url, route})

	req: client.Request
	client.request_init(&req, .Get)
	http.headers_set_content_type(&req.headers, .Json)
	http.headers_set(&req.headers, "Authorization", strings.concatenate({"Bot ", bot.token}))
	defer client.request_destroy(&req)

	res, err := client.request(&req, url)
	if err != nil {
		fmt.printf("Request failed: %s", err)
		return
	}

	// Not destroying because it's up to caller and their explicit allocator.
	// defer client.response_destroy(&res)

	body, allocation, berr := client.response_body(&res)
	if berr != nil {
		fmt.printf("Error retrieving response body: %s", berr)
		return
	}
	// Not destroying because it's up to caller and their explicit allocator.
	// defer client.body_destroy(body, allocation)

	switch v in body {
	case client.Body_Plain:
		cloned := strings.clone(v)
		return cloned, true

	case client.Body_Url_Encoded:
	case client.Body_Error:
	}

	return
}

post :: proc(
	bot: Client,
	route: string,
	body_data: any,
	method: http.Method = .Post,
	allocator := context.allocator,
) -> (
	response_body: string,
	ok: bool,
) {
	context.allocator = allocator
	response_body = ""
	ok = false

	url := strings.concatenate({bot.public_api_url, route})

	req: client.Request
	client.request_init(&req, method)
	http.headers_set(&req.headers, "Authorization", strings.concatenate({"Bot ", bot.token}))
	client.with_json(&req, body_data)

	res, err := client.request(&req, url)
	defer client.request_destroy(&req)
	if err != nil {
		fmt.printfln("Request failed: %s {}", err, #location())
	} else {
		fmt.printf("{}", transmute(string)res._body.buf[:])
	}

	return transmute(string)res._body.buf[:], true
}

update :: proc(bot: ^Client) -> bool {
	for !bot.gateway_data.wants_to_disconnect {
		// TODO: Just spin lol.
		time.sleep(time.Second * 1)
		return true
	}

	return false
}

snowflake_to_time :: proc(snowflake: Snowflake) -> time.Time {
	shifted := snowflake >> 22
	date := time.from_nanoseconds((i64(shifted) + EPOCH) * auto_cast time.Millisecond)
	return date
}

@(private = "package")
str_to_bytes :: proc(s: string) -> []byte {
	b := transmute([]byte)s
	return b
}
