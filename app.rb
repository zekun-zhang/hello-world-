require 'sinatra'
require 'sinatra/json'
require 'json'

set :port, 8080
set :bind, '0.0.0.0'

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

MAX_TODO_LENGTH = 500
MAX_TODOS = 1000

post '/api/todos' do
  begin
    data = JSON.parse(request.body.read)
  rescue JSON::ParserError
    halt 400, json(error: 'Invalid JSON')
  end
  halt 400, json(error: 'Invalid request body') unless data.is_a?(Hash)

  text = data['text']
  halt 400, json(error: 'text must be a string') unless text.is_a?(String)
  text = text.strip
  halt 400, json(error: 'text is required') if text.empty?
  halt 400, json(error: "text must be at most #{MAX_TODO_LENGTH} characters") if text.length > MAX_TODO_LENGTH
  halt 429, json(error: 'Too many todos') if $todos.size >= MAX_TODOS

  todo = { id: $next_id, text: text, done: false, created_at: Time.now.to_s }
  $next_id += 1
  $todos << todo
  status 201
  json todo
end

patch '/api/todos/:id' do
  todo = $todos.find { |t| t[:id] == params[:id].to_i }
  halt 404, json(error: 'Not found') unless todo
  todo[:done] = !todo[:done]
  json todo
end

delete '/api/todos/:id' do
  $todos.reject! { |t| t[:id] == params[:id].to_i }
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
