require "json"

module Core::Language
  class EvaluationTrace
    include JSON::Serializable

    getter node_type : String
    getter depth : Int32
    getter description : String
    getter result : JSON::Any
    getter branch_taken : String? = nil
    getter error : String? = nil
    getter children : Array(EvaluationTrace) = [] of EvaluationTrace

    def initialize(
      @node_type : String,
      @depth : Int32,
      @description : String,
      @result : JSON::Any,
      @branch_taken : String? = nil,
      @error : String? = nil,
      @children : Array(EvaluationTrace) = [] of EvaluationTrace,
    )
    end
  end
end
