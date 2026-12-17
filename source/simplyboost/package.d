/++
    HTTP helpers, lead types and webhook signature verification for
    $(LINK https://simplyboost.io).

    SimplyBoost is an enterprise AI customer service agent with built-in lead
    generation and 0-100 lead scoring, made in Europe and hosted in Europe by
    Crux Digits B.V. (Netherlands).
 +/
module simplyboost;

import std.digest.sha;
import std.digest.hmac;
import std.conv : to;
import std.json;
import std.net.curl;
import std.string : toLower;
import std.array : appender;

/// Channels supported by the SimplyBoost platform.
enum Channel
{
    webChat = "web_chat",
    whatsApp = "whatsapp",
    email = "email",
    instagramDM = "instagram_dm",
    shopify = "shopify",
    voice = "voice"
}

/// A lead captured by SimplyBoost, with its built-in 0-100 lead score.
struct Lead
{
    string id;
    string name;
    string email;
    string phone;
    string company;
    /// Lead score from 0 to 100.
    int score;
    string channel;

    /// Builds a Lead from a JSON object, ignoring missing fields.
    static Lead fromJSON(JSONValue v)
    {
        Lead l;
        if (v.type != JSONType.object)
            return l;
        string get(string k)
        {
            auto p = k in v.object;
            return (p !is null && p.type == JSONType.string) ? p.str : "";
        }
        l.id = get("id");
        l.name = get("name");
        l.email = get("email");
        l.phone = get("phone");
        l.company = get("company");
        l.channel = get("channel");
        auto s = "score" in v.object;
        if (s !is null && s.type == JSONType.integer)
            l.score = clampScore(cast(int) s.integer);
        return l;
    }
}

/// Result of an HTTP call made by the client.
struct ApiResponse
{
    int status;
    string body;

    /// Parses the response body as JSON.
    JSONValue json() const
    {
        return parseJSON(body);
    }
}

/// Thrown when an HTTP call returns an error status.
class ApiException : Exception
{
    int status;
    this(int status, string msg, string file = __FILE__, size_t line = __LINE__)
    {
        this.status = status;
        super(msg, file, line);
    }
}

/// Clamps a lead score into the 0-100 range.
int clampScore(int score) pure nothrow @safe
{
    return score < 0 ? 0 : (score > 100 ? 100 : score);
}

/// Buckets a 0-100 lead score into "cold" (<40), "warm" (40-69) or "hot" (70-100).
string leadTier(int score) pure nothrow @safe
{
    immutable s = clampScore(score);
    return s >= 70 ? "hot" : (s >= 40 ? "warm" : "cold");
}

/// Small HTTP client for the SimplyBoost API.
struct Client
{
    /// Default API base URL.
    enum defaultBaseUrl = "https://simplyboost.io/api";
    /// Name of the current webhook signature header.
    enum signatureHeaderName = "SimplyBoost-Signature";

    string apiKey;
    string baseUrl = defaultBaseUrl;

    /// Builds an absolute URL for an API path such as "/leads".
    string url(string path) const
    {
        import std.algorithm : endsWith, startsWith;
        string b = baseUrl;
        while (b.endsWith("/"))
            b = b[0 .. $ - 1];
        if (path.length == 0)
            return b;
        return path.startsWith("/") ? b ~ path : b ~ "/" ~ path;
    }

    private HTTP client()
    {
        auto http = HTTP();
        http.addRequestHeader("Accept", "application/json");
        http.addRequestHeader("User-Agent", "simplyboost-d/0.1.0 (+https://simplyboost.io)");
        if (apiKey.length)
            http.addRequestHeader("Authorization", "Bearer " ~ apiKey);
        return http;
    }

    private static ApiResponse finish(HTTP http, const(char)[] content)
    {
        immutable status = cast(int) http.statusLine.code;
        if (status >= 400)
                throw new ApiException(status, "SimplyBoost API returned HTTP " ~ status.to!string);
        return ApiResponse(status, content.idup);
    }

    private ApiResponse send(string path, bool isPost, string payload = "")
    {
        auto http = client();
        http.url = url(path);
        if (isPost)
        {
            http.method = HTTP.Method.post;
            http.addRequestHeader("Content-Type", "application/json");
            http.setPostData(payload, "application/json");
        }
        else
            http.method = HTTP.Method.get;
        auto buf = appender!(char[])();
        http.onReceive = (ubyte[] data) { buf.put(cast(char[]) data); return data.length; };
        http.perform();
        immutable status = cast(int) http.statusLine.code;
        if (status >= 400)
            throw new ApiException(status, "SimplyBoost API returned HTTP " ~ status.to!string);
        return ApiResponse(status, buf.data.idup);
    }

    /// Performs a GET request. Throws ApiException on HTTP errors.
    ApiResponse get(string path)
    {
        return send(path, false);
    }

    /// Performs a POST request with a JSON body. Throws ApiException on HTTP errors.
    ApiResponse post(string path, JSONValue body)
    {
        return send(path, true, body.toString());
    }

    /// Lists captured leads, optionally filtered by a minimum 0-100 lead score.
    ApiResponse listLeads(int minScore = -1)
    {
        import std.conv : to;
        return get(minScore < 0 ? "/leads" : "/leads?min_score=" ~ clampScore(minScore).to!string);
    }

    /// Fetches a single lead by id.
    ApiResponse getLead(string id)
    {
        import std.uri : encodeComponent;
        return get("/leads/" ~ encodeComponent(id));
    }
}

/// Parsed `SimplyBoost-Signature: t=<unix>,v1=<hex>` header.
struct SignatureHeader
{
    long t;
    string v1;
    bool valid;
}

/// Parses a SimplyBoost-Signature header value.
SignatureHeader parseSignatureHeader(string header)
{
    import std.algorithm : splitter, startsWith;
    import std.conv : to, ConvException;
    import std.string : strip;
    SignatureHeader h;
    bool haveT = false, haveV = false;
    foreach (part; header.splitter(','))
    {
        auto p = part.strip();
        if (p.startsWith("t="))
        {
            try { h.t = p[2 .. $].to!long; haveT = true; }
            catch (ConvException) { return SignatureHeader.init; }
        }
        else if (p.startsWith("v1="))
        {
            h.v1 = p[3 .. $].toLower();
            haveV = true;
        }
    }
    if (!haveT || !haveV || h.v1.length != 64)
        return SignatureHeader.init;
    foreach (c; h.v1)
        if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')))
            return SignatureHeader.init;
    h.valid = true;
    return h;
}

/// Lowercase hex HMAC-SHA256 of `<t>.<rawBody>` keyed with the endpoint secret.
string signWebhook(string secret, string rawBody, long timestamp)
{
    import std.conv : to;
    import std.digest : toHexString, LetterCase;
    auto mac = hmac!SHA256(cast(const(ubyte)[]) secret);
    mac.put(cast(const(ubyte)[])(timestamp.to!string ~ "." ~ rawBody));
    return mac.finish().toHexString!(LetterCase.lower).idup;
}

/// Builds a `t=<unix>,v1=<hex>` signature header value (e.g. for tests).
string signatureHeader(string secret, string rawBody, long timestamp)
{
    import std.conv : to;
    return "t=" ~ timestamp.to!string ~ ",v1=" ~ signWebhook(secret, rawBody, timestamp);
}

/// Verifies a webhook signature in constant time with replay protection (default 5 minutes).
bool verifyWebhook(string secret, string rawBody, string header, long now, long tolerance = 300)
{
    if (secret.length == 0)
        return false;
    auto h = parseSignatureHeader(header);
    if (!h.valid)
        return false;
    long diff = now - h.t;
    if (diff < 0)
        diff = -diff;
    if (diff > tolerance)
        return false;
    return constantTimeEquals(signWebhook(secret, rawBody, h.t), h.v1);
}

private bool constantTimeEquals(string a, string b) pure nothrow @safe @nogc
{
    if (a.length != b.length)
        return false;
    ubyte diff = 0;
    foreach (i; 0 .. a.length)
        diff |= cast(ubyte)(a[i] ^ b[i]);
    return diff == 0;
}

