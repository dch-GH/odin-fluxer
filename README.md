> ⚠ This is an untested and unfinished library. This library depends upon [odin-http](https://github.com/laytan/odin-http) which is unstable
> and will be deprecated when/if it is merged into Odin's core package folder.

# odin-fluxer

[Fluxer](https://fluxer.com/) API library for [Odin](https://odin-lang.org/).

Basic example:

```odin
main :: proc() {
	TOKEN :: ">your_token_here<"
	bot, bot_ok := fluxer.login(TOKEN)

	if !bot_ok {
		fmt.println("Couldn't login!")
		return
	}

	// Assign event proc pointers before connecting to the gateway.
	bot.events.ready = bot_on_ready
	bot.events.message_create = bot_on_message_create

	// Gateway access:
	fluxer.connect_to_gateway(&bot)
	defer fluxer.disconnect_from_gateway(&bot)

	// Bot update loop.
	// You DO NOT need to use this, this is just a built-in
	// quick way to get a loop for spinning to keep the gateway thread going.
	for fluxer.update(&bot) {

	}

	fmt.println("Goodbye...")
}

bot_on_ready :: proc(bot: ^fluxer.Client, event: fluxer.Dispatch_Ready) {
	fmt.printfln("'READY' event received: {}", event)
}

bot_on_message_create :: proc(bot: ^fluxer.Client, event: fluxer.Dispatch_Message) {
	fmt.printfln("User: {} posted a message: {}", event.author.username, event.content)
	// Ping pong behavior.
	if event.content == "ping" {
		fluxer.message_send(bot^, event.channel_id, "Pong!")
	}
}
```

Working with guilds/messages:

```odin
// Get all guilds the bot is in.
all_guilds, all_guilds_ok := fluxer.guilds_get_all(bot, context.temp_allocator)

// Get a specific guild by id.
guild, guild_ok := fluxer.guild_get(bot, 1563117912532874662)

if guild_ok {
	fmt.println(guild)
	chs := guild.channels[:]
	filtered, error := slice.filter(
		chs,
		proc(c: fluxer.Channel) -> bool {return c.name == "foobarfizz"},
		context.temp_allocator,
	)

	channel_i_care_about := filtered[0]

	// Get a timestamp from any snowflake.
	guild_timestamp := fluxer.snowflake_to_time(channel_i_care_about.guild_id)
	guild_age := time.since(guild_timestamp)

	fmt.printfln("Guild is {} old.", guild_age)
	fmt.printfln("Guild is {} days old.", time.duration_hours(guild_age) / 24)

	msgs, msgs_ok := fluxer.messages_get(bot, channel_i_care_about.id)
	if msgs_ok {
		#reverse for x in msgs {
			fmt.printfln("Message: {} @  {}", x.content, fluxer.snowflake_to_time(x.id))
		}
	}

	// Delete a message.
	fluxer.message_delete(bot, msgs[0])

	// Or bulk delete messages.
	fluxer.messages_delete_bulk(bot, channel_i_care_about.id, msgs[:])

	// Sending a message.
	fluxer.message_send(
		bot,
		channel_i_care_about.id,
		fmt.tprintf("This is a message from the bot.\n Current time is: {}.", time.now()),
	)
}
```
