package fluxer

import "core:encoding/json"
import "core:fmt"
import "core:nbio"
import "core:strings"
import "core:time"
import http "odin-http"
import client "odin-http/client"
import "vendor:curl"

FLUXER_SITE_URL :: "https://fluxer.com"
// FLUXER_GATEWAY :: "wss://gateway.fluxer.app/?v=1&encoding=json"

// Epoch offset for Fluxer (identical to Discord).
// This is = 2015-01-01T00:00:00.000Z
EPOCH: i64 : 1420070400000

Snowflake :: distinct u64

// Snowflake as a packed bit_field.
// Not really useful?
// Snowflake_Field :: bit_field u64 {
// 	sequence:  u16 | 12,
// 	worker_id: u32 | 10,
// 	timestamp: i64 | 41,
// 	_:         u8  | 1, // Always zero
// }

Well_Known :: struct {
	api_code_version: int,
	// Just leaving this as a reminder
	// for myself in the future
	// that the JSON core lib is so good.
	// You can do something like EITHER use a map OR
	// have them as struct members explicitly, both work.
	// endpoints:        map[string]string,
	endpoints:        struct {
		api_public: string,
		gateway:    string,
	},
}

// We use language like "bot" in this file because of the http "client" name collision.
// In reality, things like Discord or Fluxer libraries are really meant to be generic "clients" or
// "applications", not specifically limited to just "bots".
Fluxer_Client :: struct {
	token:          string,
	public_api_url: string,
	gateway_url:    string,
}

login :: proc(token: string, allocator := context.allocator) -> (bot: Fluxer_Client, ok: bool) {
	context.allocator = allocator

	bot = Fluxer_Client {
		token = token,
	}
	ok = false

	// Well-known is just basically "here are the endpoints you need to work with our API".
	// I guess they could change at any time? But couldn't the url to get this endpoint change too?
	well_known_url: string = strings.concatenate({FLUXER_SITE_URL, "/.well-known/fluxer"})

	res, res_error := client.get(well_known_url, context.temp_allocator)
	fmt.println(res.status)
	assert(res_error == nil, fmt.tprintf("Got response error: {}", res_error))

	if res_error == nil {
		body, _, _ := client.response_body(&res)
		switch b in body {
		case client.Body_Plain:
			wk: Well_Known
			json_err := json.unmarshal(
				transmute([]byte)b,
				&wk,
				allocator = context.temp_allocator,
				flags = {.Skip_Validation},
			)
			fmt.assertf(json_err == nil, "{}", json_err)
			fmt.println(wk.endpoints.api_public)
			bot.public_api_url = strings.concatenate({wk.endpoints.api_public, "/v1"})
			bot.gateway_url = wk.endpoints.gateway
			fmt.println(bot.public_api_url)
			auth_url := strings.concatenate({bot.public_api_url, "/auth"})

			// fmt.println(auth_url)
			req: client.Request
			client.request_init(&req, .Get)
			http.headers_set_content_type(&req.headers, .Json)
			http.headers_set(&req.headers, "Authorization", strings.concatenate({"Bot ", token}))
			defer client.request_destroy(&req)

			// fmt.println(req)
			res, err := client.request(&req, auth_url)
			if err != nil {
				fmt.printf("Request failed: %s", err)
				return
			}
			defer client.response_destroy(&res)

			body, allocation, berr := client.response_body(&res)
			if berr != nil {
				fmt.printf("Error retrieving response body: %s", berr)
				return
			}
			defer client.body_destroy(body, allocation)
			ok = true
		case client.Body_Url_Encoded:
		case client.Body_Error:
		}
	}

	// client.request_destroy(&req)
	return
}

connect_to_gateway :: proc(bot: ^Fluxer_Client) -> (ok: bool) {
	assert(len(bot.gateway_url) > 0)
	fmt.println(bot.gateway_url)

	h := curl.easy_init()
	curl.easy_setopt(h, .URL, bot.gateway_url)
	curl.easy_setopt(h, .CONNECT_ONLY, 2)

	res_code := curl.easy_perform(h)
	fmt.println(res_code)
	if res_code != .E_OK {
		return false
	}

	return true

	// buffer: [2048]u8
	// rec: int
	// curl.ws_recv(h, cast(rawptr)&buffer, 2048, auto_cast &rec)
}

route :: proc(
	bot: Fluxer_Client,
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

str_to_bytes :: proc(s: string) -> []byte {
	b := transmute([]byte)s
	return b
}

snowflake_to_time :: proc(snowflake: Snowflake) -> time.Time {
	shifted := snowflake >> 22
	date := time.from_nanoseconds((i64(shifted) + EPOCH) * auto_cast time.Millisecond)
	return date
}
