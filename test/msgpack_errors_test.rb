module MessagePack
  def self.pack(obj)
    raise $pack_error
  end

  def self.unpack(bytes)
    raise $unpack_error
  end
end

class ReplyCore
  def _poll(id)
    1
  end

  def _result(id)
    [0, ""]
  end

  def _signature(name)
    nil
  end
end

class MsgpackErrorsTest < Picotest::Test
  def teardown
    Multicore.close
  end

  def failure
    yield
    nil
  rescue => e
    e
  end

  def reply_job
    Multicore::Job.new(ReplyCore.new, 0, "kern")
  end

  def test_a_range_error_from_pack_raises_range_error_and_does_not_start_the_worker
    $pack_error = RangeError.new("integer out of range")
    e = failure { Multicore.run(:echo, 1) }
    assert e.is_a?(Multicore::RangeError)
    assert e.message.include?("echo")
    assert e.message.include?("integer out of range")
    assert_false Multicore.running?
  end

  def test_a_type_error_from_pack_raises_type_error_and_does_not_start_the_worker
    $pack_error = TypeError.new("can't pack Object")
    e = failure { Multicore.run(:echo, 1) }
    assert e.is_a?(Multicore::TypeError)
    assert e.message.include?("echo")
    assert e.message.include?("can't pack Object")
    assert_false Multicore.running?
  end

  def test_a_malformed_reply_raises_error
    $unpack_error = MessagePack::MalformedFormatError.new("unexpected end of data")
    e = failure { reply_job.value(timeout_ms: nil) }
    assert_equal Multicore::Error, e.class
    assert e.message.include?("kern")
    assert e.message.include?("unexpected end of data")
  end

  def test_an_ext_type_reply_raises_error
    $unpack_error = MessagePack::UnknownExtTypeError.new("unknown ext type")
    e = failure { reply_job.value(timeout_ms: nil) }
    assert_equal Multicore::Error, e.class
    assert e.message.include?("unknown ext type")
  end

  def test_a_range_error_from_unpack_raises_range_error
    $unpack_error = RangeError.new("integer out of range")
    e = failure { reply_job.value(timeout_ms: nil) }
    assert e.is_a?(Multicore::RangeError)
    assert e.message.include?("kern")
  end

  def test_any_other_error_from_unpack_stays_on_the_job
    $unpack_error = ArgumentError.new("unexpected")
    job = reply_job
    assert failure { job.value(timeout_ms: nil) }.is_a?(ArgumentError)
    assert failure { job.value(timeout_ms: nil) }.is_a?(ArgumentError)
  end
end
