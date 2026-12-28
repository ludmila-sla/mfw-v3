-module(mfw_books).

-export([visible/2, listing/1, owned/2, summaries/1, summary/1, view/2, chapter/2, chapters/1,
    ordered/2, minutes/1, slug/1]).

-spec listing(mfw_auth:session()) -> map().
listing(Session) ->
    Base = #{<<"state">> => <<"published">>},
    case mfw_age:may_see_adult(Session) of
        true -> Base;
        false -> Base#{<<"age">> => #{<<"$ne">> => <<"18+">>}}
    end.

-spec visible(binary(), mfw_auth:session()) -> map().
visible(Slug, Session) ->
    case mfw_db:find_one(<<"books">>, #{<<"slug">> => Slug, <<"state">> => <<"published">>}) of
        #{<<"age">> := <<"18+">>} = Book ->
            case mfw_age:may_see_adult(Session) orelse owns(Book, Session) of
                true -> Book;
                false -> mfw_reply:stop(forbidden)
            end;
        Book ->
            mfw_reply:found(Book)
    end.

owns(#{<<"authorId">> := Id}, #{user := #{<<"_id">> := Id}}) -> true;
owns(_, _) -> false.

-spec owned(binary(), mfw_auth:session()) -> map().
owned(Slug, #{user := #{<<"_id">> := UserId}}) ->
    Filter = #{<<"slug">> => Slug,
        <<"state">> => #{<<"$nin">> => [<<"purging">>, <<"purged">>]}},
    case mfw_reply:found(mfw_db:find_one(<<"books">>, Filter)) of
        #{<<"authorId">> := UserId} = Book -> Book;
        _ -> mfw_reply:stop(forbidden)
    end.

-spec summaries([map()]) -> [map()].
summaries(Books) ->
    Authors = mfw_users:by_ids([Id || #{<<"authorId">> := Id} <- Books]),
    [build(Book, maps:get(maps:get(<<"authorId">>, Book), Authors)) || Book <- Books].

-spec summary(map()) -> map().
summary(Book) ->
    [Summary] = summaries([Book]),
    Summary.

build(Book, #{<<"username">> := Username, <<"name">> := Name}) ->
    #{
        slug => maps:get(<<"slug">>, Book),
        title => maps:get(<<"title">>, Book),
        author => #{username => Username, name => Name},
        category => maps:get(<<"category">>, Book),
        tags => maps:get(<<"tags">>, Book),
        age => maps:get(<<"age">>, Book),
        rating => rating(Book),
        coverUrl =>
            case Book of
                #{<<"cover">> := Key} when is_binary(Key) -> mfw_s3:view_url(Key);
                _ -> null
            end
    }.

rating(#{<<"ratingCount">> := Count, <<"ratingSum">> := Sum}) when Count > 0 ->
    round(Sum / Count * 10) / 10;
rating(_) ->
    null.

-spec view(map(), [map()]) -> map().
view(Book, Chapters) ->
    (summary(Book))#{
        synopsis => maps:get(<<"synopsis">>, Book),
        warnings => maps:get(<<"warnings">>, Book),
        chapters => Chapters
    }.

-spec chapters(map()) -> [map()].
chapters(#{<<"_id">> := BookId} = Book) ->
    ordered(Book, mfw_db:find(<<"chapters">>, #{<<"bookId">> => BookId},
        #{projection => #{<<"blocks">> => 0, <<"published.blocks.text">> => 0}})).

-spec ordered(map(), [map()]) -> [map()].
ordered(#{<<"chapterOrder">> := Order}, Chapters) ->
    ById = maps:from_list([{Id, Chapter} || #{<<"_id">> := Id} = Chapter <- Chapters]),
    [maps:get(Id, ById) || Id <- Order, is_map_key(Id, ById)].

-spec chapter(map(), binary()) -> map().
chapter(#{<<"_id">> := BookId}, ChapterId) ->
    mfw_reply:found(mfw_db:find_one(<<"chapters">>, #{<<"_id">> => ChapterId, <<"bookId">> => BookId})).

-spec minutes([map()]) -> non_neg_integer().
minutes(Blocks) ->
    Words = lists:sum([length(string:lexemes(Text, " \n\t")) || #{<<"text">> := Text} <- Blocks]),
    max(1, (Words + 199) div 200).

-spec slug(binary()) -> binary().
slug(Title) ->
    <<Plain/binary>> = unicode:characters_to_nfd_binary(string:lowercase(Title)),
    Ascii = << <<C>> || <<C/utf8>> <= Plain, C < 128 >>,
    Dashed = re:replace(Ascii, "[^a-z0-9]+", "-", [global, {return, binary}]),
    Cut = binary:part(Dashed, 0, min(80, byte_size(Dashed))),
    case re:replace(Cut, "^-+|-+$", "", [global, {return, binary}]) of
        <<>> -> <<"obra">>;
        <<Slug/binary>> -> Slug
    end.
