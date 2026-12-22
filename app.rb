require 'sinatra'
require 'sinatra/json'
require 'json'

set :port, 8080
# Bind to localhost by default; override with BIND=0.0.0.0 to expose publicly
set :bind, ENV.fetch('BIND', '127.0.0.1')

# In-memory todo store
$todos = []
$next_id = 1
$lock = Mutex.new

MAX_TODOS = 1000
MAX_TEXT_LENGTH = 500
MAX_BODY_BYTES = 10_000

# Pages
get '/' do
  erb :home, layout: :layout
end

get '/about' do
  erb :about, layout: :layout
end

get '/contact' do
  erb :contact, layout: :layout
end

# API endpoints
get '/api/todos' do
  json $todos
end

post '/api/todos' do
  # Requiring a JSON content type blocks cross-site form POSTs (CSRF)
  unless request.media_type == 'application/json'
    halt 415, json(error: 'Content-Type must be application/json')
  end

  body = request.body.read(MAX_BODY_BYTES + 1).to_s
  halt 413, json(error: 'Request body too large') if body.bytesize > MAX_BODY_BYTES

  data = begin
    JSON.parse(body)
  rescue JSON::ParserError
    halt 400, json(error: 'Invalid JSON')
  end
  halt 400, json(error: 'JSON body must be an object') unless data.is_a?(Hash)

  text = data['text']
  halt 422, json(error: 'text must be a string') unless text.is_a?(String)
  text = text.strip
  halt 422, json(error: 'text must not be empty') if text.empty?
  if text.length > MAX_TEXT_LENGTH
    halt 422, json(error: "text must be at most #{MAX_TEXT_LENGTH} characters")
  end

  $lock.synchronize do
    halt 429, json(error: 'Todo limit reached') if $todos.size >= MAX_TODOS
    todo = { id: $next_id, text: text, done: false, created_at: Time.now.to_s }
    $next_id += 1
    $todos << todo
    status 201
    json todo
  end
end

patch '/api/todos/:id' do
  $lock.synchronize do
    todo = $todos.find { |t| t[:id] == params[:id].to_i }
    halt 404, json(error: 'Not found') unless todo
    todo[:done] = !todo[:done]
    json todo
  end
end

delete '/api/todos/:id' do
  $lock.synchronize do
    removed = $todos.reject! { |t| t[:id] == params[:id].to_i }
    halt 404, json(error: 'Not found') unless removed
  end
  json success: true
end

get '/api/stats' do
  json(
    total: $todos.size,
    done: $todos.count { |t| t[:done] },
    pending: $todos.count { |t| !t[:done] },
    server_time: Time.now.to_s,
    ruby_version: RUBY_VERSION
  )
end
