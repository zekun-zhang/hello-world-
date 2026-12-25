require 'sinatra'
require 'sinatra/json'
require 'json'

set :port, 8080
# Bind to localhost by default; set BIND=0.0.0.0 to expose the app deliberately.
set :bind, ENV.fetch('BIND', '127.0.0.1')

MAX_TODO_LENGTH = 500
MAX_BODY_BYTES = 10_000
TODO_MUTEX = Mutex.new

# In-memory todo store
$todos = []
$next_id = 1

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
  # Require JSON content type (blocks cross-site simple-form/text/plain POSTs)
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
  halt 400, json(error: 'JSON object expected') unless data.is_a?(Hash)

  text = data['text']
  halt 422, json(error: 'text must be a string') unless text.is_a?(String)
  text = text.strip
  halt 422, json(error: 'text must not be empty') if text.empty?
  halt 422, json(error: "text must be at most #{MAX_TODO_LENGTH} characters") if text.length > MAX_TODO_LENGTH

  todo = TODO_MUTEX.synchronize do
    t = { id: $next_id, text: text, done: false, created_at: Time.now.to_s }
    $next_id += 1
    $todos << t
    t
  end
  status 201
  json todo
end

patch '/api/todos/:id' do
  todo = TODO_MUTEX.synchronize do
    t = $todos.find { |x| x[:id] == params[:id].to_i }
    t[:done] = !t[:done] if t
    t
  end
  halt 404, json(error: 'Not found') unless todo
  json todo
end

delete '/api/todos/:id' do
  removed = TODO_MUTEX.synchronize { $todos.reject! { |t| t[:id] == params[:id].to_i } }
  halt 404, json(error: 'Not found') unless removed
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
