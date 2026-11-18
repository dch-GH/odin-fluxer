package fluxer

Guild :: struct {
	id:            Snowflake,
	name:          string, // 1-100 characters
	icon:          Maybe(string),
	banner:        Maybe(string),
	banner_width:  Maybe(int),
	banner_height: Maybe(int),
	splash:        Maybe(string),
	channels:      [dynamic]Channel,
}

Channel_Type :: enum u16 {
	Guild_Text = 0,
	DM,
	Guild_Voice,
	Group_DM,
	Guild_Category,
	Guild_Announcement,
	Announcement_Thread = 10,
	Public_Thread,
	Private_Thread,
	Guild_Forum = 15,
	Guild_Media = 16,
	Guild_Link = 998,
	DM_Personal_Notes = 999,
}

Channel :: struct {
	id:       Snowflake,
	type:     Channel_Type,
	guild_id: Snowflake, // Optional,
	name:     string, // Optional,
}

User :: struct {
	id:            Snowflake,
	username:      string, // The username (1-32 ASCII letters, digits or underscores)
	discriminator: string,
	global_name:   Maybe(string),
	avatar:        Maybe(string),
	avatar_color:  Maybe(int), // The 24-bit RGB color taken from the avatar, or null
	is_bot:        bool,
}

Partial_User :: struct {
	id:            Snowflake,
	username:      string, // The username (1-32 ASCII letters, digits or underscores)
	discriminator: string,
	global_name:   Maybe(string),
	avatar:        Maybe(string),
	avatar_color:  Maybe(int), // The 24-bit RGB color taken from the avatar, or null
	is_bot:        bool, // Optional,
	is_system:     bool, // Optional,
	flags:         int,
	mention_flags: int, // Optional,
}

Message_Type :: enum u8 {
	Default = 0,
	Recipient_Add,
	Recipient_Remove,
	Call,
	Channel_Name_Change,
	Channel_Icon_Change,
	Channel_Pinned_Message,
	User_Join = 7,
	Channel_Follow_Add = 12,
	Thread_Created = 18,
	Reply = 19,
	Thread_Starter_Message = 21,
}

Message_Flag :: enum u8 {
	Crossposted,
	Is_Crosspost,
	Suppress_Embeds,
	Source_Message_Deleted,
	Has_Thread,
	Failed_To_Mention_Some_Roles_In_Thread,
	Suppress_Notifications,
	Voice_Message,
}

Message :: struct {
	id:         Snowflake,
	channel_id: Snowflake,
	author:     Partial_User,
	webhook_id: Snowflake, // Optional,
	type:       Message_Type,
	flags:      bit_set[Message_Flag],
	content:    string,
}
