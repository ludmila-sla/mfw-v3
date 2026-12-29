-module(mfw_s3).

-export([upload_url/3, view_url/1, get/1, put/3, delete/1, ensure_bucket/0]).

-define(UPLOAD_SECONDS, 300).
-define(TIMEOUT_MS, 10000).

-spec upload_url(binary(), binary(), pos_integer()) -> #{url := binary(), headers := map(), expiresIn := pos_integer()}.
upload_url(Key, ContentType, Size) ->
    Headers = [{<<"content-length">>, integer_to_binary(Size)}, {<<"content-type">>, ContentType}],
    #{s3_public_endpoint := Endpoint} = config(),
    Url = presign(<<"PUT">>, Endpoint, path(Key), Headers, erlang:system_time(second), ?UPLOAD_SECONDS),
    #{url => Url, headers => #{<<"content-type">> => ContentType}, expiresIn => ?UPLOAD_SECONDS}.

-spec view_url(binary()) -> binary().
view_url(Key) ->
    #{s3_public_endpoint := Endpoint} = config(),
    Now = erlang:system_time(second),
    presign(<<"GET">>, Endpoint, path(Key), [], Now - Now rem 3600, 7200).

-spec get(binary()) -> {ok, binary()} | not_found.
get(Key) ->
    case request(get, <<"GET">>, path(Key), none) of
        {200, Body} -> {ok, Body};
        {404, _} -> not_found
    end.

-spec put(binary(), binary(), binary()) -> ok.
put(Key, ContentType, Body) ->
    {200, _} = request(put, <<"PUT">>, path(Key), {ContentType, Body}),
    ok.

-spec delete(binary()) -> ok.
delete(Key) ->
    {Status, _} = request(delete, <<"DELETE">>, path(Key), none),
    true = Status < 300 orelse Status =:= 404,
    ok.

-spec ensure_bucket() -> ok.
ensure_bucket() ->
    #{s3_bucket := Bucket} = config(),
    {Status, _} = request(put, <<"PUT">>, <<"/", Bucket/binary>>, {<<"application/octet-stream">>, <<>>}),
    true = Status =:= 200 orelse Status =:= 409,
    ok.

request(Method, Verb, Path, Payload) ->
    #{s3_endpoint := Endpoint} = config(),
    Url = binary_to_list(presign(Verb, Endpoint, Path, [], erlang:system_time(second), 60)),
    Request =
        case Payload of
            none -> {Url, []};
            {ContentType, Body} -> {Url, [], binary_to_list(ContentType), Body}
        end,
    Options = [{timeout, ?TIMEOUT_MS}, {connect_timeout, 2000}],
    case httpc:request(Method, Request, Options, [{body_format, binary}]) of
        {ok, {{_, Status, _}, _, Response}} when Status < 500 -> {Status, Response};
        _ -> throw(unavailable)
    end.

path(Key) ->
    #{s3_bucket := Bucket} = config(),
    <<"/", Bucket/binary, "/", Key/binary>>.

config() ->
    persistent_term:get(mfw_config).

presign(Verb, Endpoint, Path, Headers, Time, Expires) ->
    #{s3_access_key := Access, s3_secret_key := Secret, s3_region := Region} = config(),
    HostHeader = host_header(uri_string:parse(Endpoint)),
    {{Y, Mo, D}, {H, Mi, S}} = calendar:system_time_to_universal_time(Time, second),
    Day = iolist_to_binary(io_lib:format("~4..0b~2..0b~2..0b", [Y, Mo, D])),
    Stamp = iolist_to_binary(io_lib:format("~sT~2..0b~2..0b~2..0bZ", [Day, H, Mi, S])),
    Scope = <<Day/binary, "/", Region/binary, "/s3/aws4_request">>,
    AllHeaders = lists:sort([{<<"host">>, HostHeader} | Headers]),
    Signed = iolist_to_binary(lists:join($;, [Name || {Name, _} <- AllHeaders])),
    Query = iolist_to_binary(lists:join($&, [[Name, $=, uri_string:quote(Value)] || {Name, Value} <- [
        {<<"X-Amz-Algorithm">>, <<"AWS4-HMAC-SHA256">>},
        {<<"X-Amz-Credential">>, <<Access/binary, "/", Scope/binary>>},
        {<<"X-Amz-Date">>, Stamp},
        {<<"X-Amz-Expires">>, integer_to_binary(Expires)},
        {<<"X-Amz-SignedHeaders">>, Signed}
    ]])),
    Canonical = [Verb, $\n, Path, $\n, Query, $\n,
        [[Name, $:, Value, $\n] || {Name, Value} <- AllHeaders], $\n, Signed, $\n, <<"UNSIGNED-PAYLOAD">>],
    ToSign = [<<"AWS4-HMAC-SHA256\n">>, Stamp, $\n, Scope, $\n, hex(crypto:hash(sha256, Canonical))],
    SigningKey = lists:foldl(fun(Part, Key) -> crypto:mac(hmac, sha256, Key, Part) end,
        <<"AWS4", Secret/binary>>, [Day, Region, <<"s3">>, <<"aws4_request">>]),
    Signature = hex(crypto:mac(hmac, sha256, SigningKey, ToSign)),
    <<Endpoint/binary, Path/binary, "?", Query/binary, "&X-Amz-Signature=", Signature/binary>>.

host_header(#{scheme := <<"https">>, host := Host, port := 443}) -> Host;
host_header(#{scheme := <<"http">>, host := Host, port := 80}) -> Host;
host_header(#{host := Host, port := Port}) -> <<Host/binary, ":", (integer_to_binary(Port))/binary>>;
host_header(#{host := Host}) -> Host.

hex(Bytes) ->
    binary:encode_hex(Bytes, lowercase).
