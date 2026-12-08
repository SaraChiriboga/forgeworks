require "json"

class SseBroker
  struct SseMessage
    getter event : String
    getter data : String

    def initialize(@event : String, @data : String)
    end
  end

  @@mutex = Mutex.new
  @@subscribers = Hash(Int64, Array(Channel(SseMessage))).new

  def self.subscribe(instance_id : Int64) : Channel(SseMessage)
    ch = Channel(SseMessage).new(32)
    @@mutex.synchronize do
      list = @@subscribers[instance_id]? || [] of Channel(SseMessage)
      list << ch
      @@subscribers[instance_id] = list
    end
    ch
  end

  def self.unsubscribe(instance_id : Int64, ch : Channel(SseMessage)) : Nil
    @@mutex.synchronize do
      if list = @@subscribers[instance_id]?
        list.delete(ch)
        if list.empty?
          @@subscribers.delete(instance_id)
        end
      end
    end
    ch.close unless ch.closed?
  end

  def self.publish(instance_id : Int64, event : String, payload) : Int32
    data_str = payload.is_a?(String) ? payload : payload.to_json
    msg = SseMessage.new(event, data_str)

    targets = @@mutex.synchronize do
      (@@subscribers[instance_id]? || [] of Channel(SseMessage)).dup
    end

    delivered = 0
    targets.each do |ch|
      next if ch.closed?
      select
      when ch.send(msg)
        delivered += 1
      else
        # Buffer lleno: descartamos para no bloquear al publicador
      end
    end
    delivered
  end

  def self.subscriber_count(instance_id : Int64) : Int32
    @@mutex.synchronize do
      (@@subscribers[instance_id]? || [] of Channel(SseMessage)).size
    end
  end
end
